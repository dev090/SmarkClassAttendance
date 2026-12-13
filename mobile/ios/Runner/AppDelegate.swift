import CoreLocation
import Flutter
import UIKit
import UserNotifications

/// SmartClass: while signed in we keep the app running in the background with a very low-power location
/// session (3 km accuracy: cell towers, no GPS), so beacon ranging keeps delivering with the screen off and
/// walking into or out of a classroom is noticed within seconds. Battery is saved on the Dart side
/// (power_plan.dart): away from class, Bluetooth ranging and network requests mostly stop.
/// The session is never stopped while signed in: once stopped, iOS suspends the app, and restarting it
/// from the background (on a classroom region wake) did not keep the app running in testing.
/// Requires the "location" background mode (Info.plist) and Location "Always" (enforced by the app).
@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, CLLocationManagerDelegate {
  private var keepAlive: CLLocationManager?
  /// Off only while signed out. On at launch, so a launch into the background (walking into a classroom
  /// region after iOS ended the app) stays running.
  private var keepAliveWanted = true
  private var keepAliveRunning = false
  /// keep-alive diagnostics, reported to the backend in the app's status line
  private var keepAliveFixes = 0
  private var keepAliveLastFix: Date?
  private var keepAliveError: String?
  /// Shows attendance notifications as banners even while the app is on screen. Retained here because
  /// UNUserNotificationCenter only keeps a weak reference to its delegate.
  private let notificationPresenter = NotificationPresenter()
  /// Used for the permission prompts. Must be retained while a prompt is showing.
  private lazy var permissionManager: CLLocationManager = {
    let m = CLLocationManager()
    m.delegate = self
    return m
  }()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = notificationPresenter
    // This app uses the UIScene lifecycle, where iOS never calls applicationDidEnterBackground /
    // applicationWillEnterForeground on the app delegate. The UIApplication notifications still fire,
    // so the keep-alive follows those instead.
    let center = NotificationCenter.default
    center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
      guard let self = self, self.keepAliveWanted else { return }
      self.startKeepAlive()
    }
    // Start at launch and keep it running, on screen too: iOS keeps an app awake more reliably when the
    // location session began in the foreground, and a relaunch into the background (walking back into a
    // beacon region after the app was closed) gets no "entered background" event at all.
    startKeepAlive()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // SmartClass's own location-permission channel: iOS only shows the "Change to Always Allow?" prompt
    // when Always is requested AFTER "While Using" was granted, so the app drives the two steps itself.
    let messenger = engineBridge.pluginRegistry.registrar(forPlugin: "SmartClassLocation")!.messenger()
    let channel = FlutterMethodChannel(name: "smartclass/location", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      switch call.method {
      case "status":
        result(Self.describe(self.permissionManager.authorizationStatus))
      case "servicesEnabled":
        result(CLLocationManager.locationServicesEnabled())
      case "requestWhenInUse":
        self.permissionManager.requestWhenInUseAuthorization()
        result(true)
      case "requestAlways":
        self.permissionManager.requestAlwaysAuthorization()
        result(true)
      case "keepAliveStatus":
        result(self.keepAliveSummary())
      case "appState":
        result(Self.appStateName())
      case "setKeepAlive":
        let on = call.arguments as? Bool ?? true
        self.keepAliveWanted = on
        if on { self.startKeepAlive() } else { self.stopKeepAlive() }
        result(on)
      case "openSettings":
        if let url = URL(string: UIApplication.openSettingsURLString) {
          UIApplication.shared.open(url)
        }
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    // SmartClass's local notifications ("you're marked absent"). Local, not push: they need no server
    // certificate or paid developer account, and the app is already awake in the background.
    let notifyMessenger = engineBridge.pluginRegistry.registrar(forPlugin: "SmartClassNotify")!.messenger()
    let notify = FlutterMethodChannel(name: "smartclass/notify", binaryMessenger: notifyMessenger)
    notify.setMethodCallHandler { call, result in
      switch call.method {
      case "request":
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
          DispatchQueue.main.async { result(granted) }
        }
      case "show":
        let args = call.arguments as? [String: Any] ?? [:]
        let content = UNMutableNotificationContent()
        content.title = args["title"] as? String ?? "SmartClass"
        content.body = args["body"] as? String ?? ""
        content.sound = .default
        // same id replaces the previous banner instead of stacking duplicates
        let id = args["id"] as? String ?? UUID().uuidString
        let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
          DispatchQueue.main.async { result(error == nil) }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func describe(_ s: CLAuthorizationStatus) -> String {
    switch s {
    case .authorizedAlways: return "always"
    case .authorizedWhenInUse: return "whenInUse"
    case .denied: return "denied"
    case .restricted: return "restricted"
    case .notDetermined: return "notDetermined"
    @unknown default: return "unknown"
    }
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    // the Dart side polls `status` for the UI; here we only start the keep-alive once Always is granted
    if manager.authorizationStatus == .authorizedAlways && keepAliveWanted { startKeepAlive() }
  }

  /// One line for the backend log, e.g. "keep-alive on · 42 fixes · last 1s ago · background"
  /// Straight from UIKit. Flutter's own lifecycle events are not reliable with the UIScene lifecycle.
  private static func appStateName() -> String {
    switch UIApplication.shared.applicationState {
    case .active: return "foreground"
    case .inactive: return "inactive"
    case .background: return "background"
    @unknown default: return "unknown"
    }
  }

  private func keepAliveSummary() -> String {
    let state = Self.appStateName()
    guard keepAliveRunning else {
      let why = keepAliveWanted ? "location \(Self.describe(CLLocationManager().authorizationStatus))" : "signed out"
      return "keep-alive off (\(why)) · \(state)"
    }
    let last = keepAliveLastFix.map { "last \(Int(-$0.timeIntervalSinceNow))s ago" } ?? "no fix yet"
    let err = keepAliveError.map { " · error \($0)" } ?? ""
    return "keep-alive on · \(keepAliveFixes) fixes · \(last) · \(state)\(err)"
  }

  private func startKeepAlive() {
    let status = CLLocationManager().authorizationStatus
    guard status == .authorizedAlways else { return }  // without Always iOS would stop us anyway
    if keepAlive == nil {
      let m = CLLocationManager()
      m.delegate = self
      m.desiredAccuracy = kCLLocationAccuracyThreeKilometers  // cell-tower level: very low power
      // keep the session actively delivering: proven to keep the app running for a whole class
      m.distanceFilter = kCLDistanceFilterNone
      m.pausesLocationUpdatesAutomatically = false
      m.allowsBackgroundLocationUpdates = true
      m.showsBackgroundLocationIndicator = false
      keepAlive = m
    }
    keepAlive?.startUpdatingLocation()
    keepAliveRunning = true
  }

  private func stopKeepAlive() {
    keepAlive?.stopUpdatingLocation()
    keepAliveRunning = false
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    // The position is never stored or used; only the fact that updates arrive is counted.
    guard manager === keepAlive else { return }
    keepAliveFixes += 1
    keepAliveLastFix = Date()
    keepAliveError = nil
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    guard manager === keepAlive else { return }
    keepAliveError = (error as NSError).code.description
  }
}

/// iOS hides notifications while their app is in the foreground unless the delegate asks to show them.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .list, .sound])
  }
}
