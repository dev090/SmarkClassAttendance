import 'dart:math' as math;

/// How hard the phone works for attendance. The costly parts are Bluetooth ranging and network requests,
/// so each runs at full pace only while it can change the student's attendance. The rest of the time the
/// app idles: a very low-power location session keeps it running (so walking into a classroom is noticed
/// instantly, without iOS having to relaunch it), iOS region monitoring watches for the classroom beacon,
/// and the server is asked about the class only every few minutes.
class PowerPlan {
  /// Attendance is in play or a classroom is near: status checks at full pace.
  final bool awake;

  /// Measure the distance to the classroom scanner continuously.
  final bool ranging;

  /// How often to ask the server for the class status.
  final Duration statusEvery;

  const PowerPlan({required this.awake, required this.ranging, required this.statusEvery});

  @override
  bool operator ==(Object other) =>
      other is PowerPlan && other.awake == awake && other.ranging == ranging && other.statusEvery == statusEvery;

  @override
  int get hashCode => Object.hash(awake, ranging, statusEvery);

  @override
  String toString() =>
      'plan: ${awake ? 'awake' : 'asleep'}, ranging ${ranging ? 'on' : 'off'}, status every ${statusEvery.inSeconds}s';
}

/// Attendance states where a quick update matters: checking in, in class, or briefly out of the room.
/// "left" and "unknown" students are picked up by region monitoring when they walk into the room.
const _inPlay = {'detected', 'present', 'away'};

/// While asleep: still notices a class ending or a professor's override (for the notification).
const Duration idleStatusEvery = Duration(minutes: 5);

/// [hasClass] is null while the server has not answered yet. [settling] is true for the first seconds
/// after launch, before iOS has said whether the phone is inside a classroom region.
PowerPlan powerPlan({
  required bool foreground,
  required bool? hasClass,
  String? state,
  required bool insideRoom,
  required bool settling,
  int? reportEverySec,
}) {
  final inClass = hasClass == true && _inPlay.contains(state);
  final awake = settling || inClass || insideRoom;
  final ranging = foreground || (hasClass != false && awake);
  final Duration statusEvery;
  if (foreground) {
    statusEvery = const Duration(seconds: 5);
  } else if (inClass) {
    statusEvery = Duration(seconds: math.max(15, reportEverySec ?? 15));
  } else if (awake) {
    statusEvery = const Duration(seconds: 60);
  } else {
    statusEvery = idleStatusEvery;
  }
  return PowerPlan(awake: awake, ranging: ranging, statusEvery: statusEvery);
}
