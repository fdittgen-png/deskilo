// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The chosen date of a test business in the clock of the app: it reaches every reader, leaves with the business, and real time stays
// for what belongs to the device and the person.
import 'package:deskilo/app/system_date_wiring.dart';
import 'package:deskilo/core/time/business_day_providers.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/workspace/domain/workspace_clock.dart';
import 'package:deskilo/features/workspace/providers/workspace_clock_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_clock.dart';

/// A device clock a test moves.
class _Real implements Clock {
  DateTime at = kTestNow;

  @override
  DateTime now() => at;
}

/// The clock of a business in Paris on 31 January 2027, 23:50, unless told otherwise.
WorkspaceClock _clock({bool runs = false, int daysLeft = 0, bool real = false}) => WorkspaceClock(
  workspaceId: 'a', revision: 3, timezone: 'Europe/Paris', now: DateTime.utc(2027, 1, 31, 22, 50), realNow: kTestNow,
  chosenAt: real ? null : DateTime.utc(2027, 1, 31, 22, 50), runs: runs, daysLeft: daysLeft,
);

void main() {
  final real = _Real();
  setUp(() => real.at = kTestNow);

  test('a date that stands is the same moment hours later; real time goes on', () {
    final clock = ChosenClock(businessMomentOf(_clock(), kTestNow)!, real);
    real.at = kTestNow.add(const Duration(hours: 5));
    expect(clock.now(), DateTime.utc(2027, 1, 31, 22, 50));
  });

  test('a running date goes on and waits before the midnight of the business for the jobs of the new day', () {
    final clock = ChosenClock(businessMomentOf(_clock(runs: true), kTestNow)!, real);
    real.at = kTestNow.add(const Duration(minutes: 4));
    expect(clock.now(), DateTime.utc(2027, 1, 31, 22, 54));
    real.at = kTestNow.add(const Duration(hours: 5));
    expect(clock.now().isBefore(DateTime.utc(2027, 1, 31, 23)), isTrue);
    expect(businessDateOf(clock.now(), 'Europe/Paris'), DateTime(2027, 1, 31));
  });

  test('while days wait to be run it does not run on, and real time is no chosen date', () {
    expect(businessMomentOf(_clock(runs: true, daysLeft: 2), kTestNow)!.until, isNull);
    expect(businessMomentOf(_clock(real: true), kTestNow), isNull);
  });

  test('every reader of the clock follows the business, the real clock does not', () {
    BusinessMoment? moment = businessMomentOf(_clock(), kTestNow);
    final container = ProviderContainer(overrides: [
      realClockProvider.overrideWithValue(real),
      businessMomentProvider.overrideWith((ref) => moment),
    ]);
    addTearDown(container.dispose);
    expect(container.read(clockProvider).now(), DateTime.utc(2027, 1, 31, 22, 50));
    expect(container.read(realClockProvider).now(), kTestNow);
    // another business is loading: no date is left standing
    moment = null;
    container.invalidate(businessMomentProvider);
    expect(container.read(clockProvider).now(), kTestNow);
  });

  test('a line of Me takes the date of its own business, and one without a date real time', () async {
    final container = ProviderContainer(overrides: [
      ...systemDateFromApp,
      realClockProvider.overrideWithValue(real),
      workspaceClockProvider.overrideWith((ref, id) async => id == 'a' ? (clock: _clock(), heard: kTestNow) : null),
    ]);
    addTearDown(container.dispose);
    await container.read(workspaceClockProvider('a').future);
    await container.read(workspaceClockProvider('b').future);
    expect(container.read(clockOfProvider('a')).now(), DateTime.utc(2027, 1, 31, 22, 50));
    expect(container.read(clockOfProvider('b')).now(), kTestNow);
  });
}
