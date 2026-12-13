import 'package:flutter/services.dart';

/// A notification to show the student.
class Notice {
  final String id;
  final String title;
  final String body;
  const Notice(this.id, this.title, this.body);
}

/// Statuses that mean "not counted in class right now".
const _outOfClass = {'away', 'left', 'absent'};

/// The notice to show when the student's attendance changes from [before] to [after], or null.
/// [before] is null on the first status the app sees, which never notifies: the screen shows it anyway.
Notice? absenceNotice(String? before, String? after, String course) {
  if (before == null || after == null || after == before || !_outOfClass.contains(after)) return null;
  switch (after) {
    case 'away':
      return Notice('attendance', "You're marked away from $course",
          "Your phone isn't close to the classroom scanner. Go back in to be counted present.");
    case 'left':
      return Notice('attendance', "You're marked as having left $course",
          'You were away long enough to count as leaving class early.');
    default:
      return Notice('attendance', "You're marked absent from $course", 'Your professor marked you absent from this class.');
  }
}

/// Local notifications for attendance changes. iPhone only: the native side is in ios/Runner/AppDelegate.swift.
/// On other platforms the calls are skipped quietly.
class ClassNotifier {
  static const _ch = MethodChannel('smartclass/notify');
  static bool _asked = false;

  /// Shows the iOS permission prompt the first time; later calls do nothing.
  static Future<void> requestPermission() async {
    if (_asked) return;
    _asked = true;
    try {
      await _ch.invokeMethod<bool>('request');
    } catch (_) {}
  }

  static Future<void> show(Notice n) async {
    try {
      await _ch.invokeMethod<bool>('show', {'id': n.id, 'title': n.title, 'body': n.body});
    } catch (_) {}
  }
}
