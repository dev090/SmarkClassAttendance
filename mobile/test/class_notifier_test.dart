import 'package:flutter_test/flutter_test.dart';
import 'package:smartclass_app/core/class_notifier.dart';

void main() {
  test('notifies only when the status changes to away, left or absent', () {
    expect(absenceNotice('present', 'away', 'SWE 4203')!.title, "You're marked away from SWE 4203");
    expect(absenceNotice('away', 'left', 'SWE 4203')!.title, "You're marked as having left SWE 4203");
    expect(absenceNotice('present', 'absent', 'SWE 4203')!.title, "You're marked absent from SWE 4203");
    expect(absenceNotice('away', 'absent', 'SWE 4203'), isNotNull, reason: 'the professor overriding away is news');
  });

  test('stays quiet otherwise', () {
    expect(absenceNotice(null, 'absent', 'SWE 4203'), isNull, reason: 'first status after opening the app');
    expect(absenceNotice('away', 'away', 'SWE 4203'), isNull, reason: 'no change');
    expect(absenceNotice('away', 'present', 'SWE 4203'), isNull);
    expect(absenceNotice('unknown', 'detected', 'SWE 4203'), isNull);
    expect(absenceNotice('present', 'excused', 'SWE 4203'), isNull);
    expect(absenceNotice('present', null, 'SWE 4203'), isNull);
  });
}
