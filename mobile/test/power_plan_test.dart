import 'package:flutter_test/flutter_test.dart';
import 'package:smartclass_app/core/power_plan.dart';

PowerPlan bg({bool? hasClass = true, String? state, bool inside = false, bool settling = false, int? every}) => powerPlan(
    foreground: false, hasClass: hasClass, state: state, insideRoom: inside, settling: settling, reportEverySec: every);

void main() {
  test('asleep at home: no class and not near a classroom', () {
    final p = bg(hasClass: false);
    expect(p.awake, isFalse);
    expect(p.ranging, isFalse);
    expect(p.statusEvery, idleStatusEvery);
  });

  test('left the class and walked away: asleep until iOS sees the room again', () {
    expect(bg(state: 'left').ranging, isFalse);
    expect(bg(state: 'unknown').ranging, isFalse, reason: 'not arrived yet: the region enter wakes it');
    expect(bg(state: 'left').statusEvery, idleStatusEvery);
  });

  test('in class or briefly out: awake and ranging, status at the server pace', () {
    for (final s in ['detected', 'present', 'away']) {
      final p = bg(state: s, every: 60);
      expect(p.awake, isTrue, reason: s);
      expect(p.ranging, isTrue, reason: s);
      expect(p.statusEvery, const Duration(seconds: 60));
    }
    expect(bg(state: 'present', every: 4).statusEvery, const Duration(seconds: 15), reason: 'demo mode floor');
  });

  test('inside a classroom: awake; ranging only once a class is running', () {
    expect(bg(state: 'unknown', inside: true).ranging, isTrue);
    expect(bg(state: 'left', inside: true).ranging, isTrue, reason: 'walked back in: check in again');
    final idle = bg(hasClass: false, inside: true);
    expect(idle.awake, isTrue, reason: 'notices the class starting while already in the room');
    expect(idle.ranging, isFalse);
    expect(idle.statusEvery, const Duration(seconds: 60));
  });

  test('just launched or server not answered: stay ready until we know', () {
    expect(bg(hasClass: null, settling: true).ranging, isTrue);
    expect(bg(hasClass: null).ranging, isFalse, reason: 'unreachable server at home must not drain the battery');
    expect(bg(hasClass: null, inside: true).ranging, isTrue);
  });

  test('on screen: always ranging, status every 5 s', () {
    final p = powerPlan(foreground: true, hasClass: false, insideRoom: false, settling: false);
    expect(p.ranging, isTrue);
    expect(p.awake, isFalse);
    expect(p.statusEvery, const Duration(seconds: 5));
  });
}
