// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3102 (PERF-9) — the upcoming bookings were read for the window
// `now … now + 7 days`, so every read asked for a window nobody had asked
// for before and wrote one more cache file. The window is now whole days:
// reads within one day ask for the same window, and still return only
// what starts after now.
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/core/settings/active_settings.dart';
import 'package:deskilo/core/settings/booking_windows.dart';
import 'package:deskilo/core/settings/setting_defaults.g.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

const _ws = Workspace(
  id: 'ws-a',
  name: 'ws-a',
  countryCode: 'DE',
  currencyCode: 'EUR',
  timezone: 'Europe/Berlin',
  inviteCode: 'GOODCODE22',
);

const _me = Member(
  id: 'member-1',
  workspaceId: 'ws-a',
  userId: 'user-1',
  isAdmin: false,
  isOwner: false,
  status: MemberStatus.active,
);

class _Clock implements Clock {
  DateTime instant = DateTime.utc(2026, 10, 31, 9);
  @override
  DateTime now() => instant;
}

class _Windows extends FakeReservationRepository {
  final windows = <(DateTime, DateTime)>{};

  @override
  Future<List<Reservation>> fetchWindow(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
  }) {
    windows.add((from, to));
    return super.fetchWindow(workspaceId, from: from, to: to);
  }
}

void main() {
  test('10 reads in one day ask for one window', () async {
    final clock = _Clock();
    final repo = _Windows();
    final c = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(clock), realClockProvider.overrideWithValue(clock),
        reservationRepositoryProvider.overrideWithValue(repo),
        currentWorkspaceProvider.overrideWith((ref) async => _ws),
        myMemberProvider.overrideWith((ref) async => _me),
      ],
    );
    addTearDown(c.dispose);
    for (var i = 0; i < 10; i++) {
      clock.instant = clock.instant.add(const Duration(minutes: 7));
      c.invalidate(myUpcomingReservationsProvider);
      await c.read(myUpcomingReservationsProvider.future);
    }
    expect(repo.windows, hasLength(1));
  });

  // #4571 -- the window is the reminder lookahead the workspace's settings state
  // (booking.check_in_reminder_lookahead_days), not a number of its own.
  Future<(DateTime, DateTime)> windowAsked(List<Override> settings) async {
    final repo = _Windows();
    final c = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(_Clock()), realClockProvider.overrideWithValue(_Clock()),
        reservationRepositoryProvider.overrideWithValue(repo),
        currentWorkspaceProvider.overrideWith((ref) async => _ws),
        myMemberProvider.overrideWith((ref) async => _me),
        ...settings,
      ],
    );
    addTearDown(c.dispose);
    await c.read(myUpcomingReservationsProvider.future);
    return repo.windows.single;
  }

  test('the window follows the lookahead the settings state', () async {
    final (from, to) = await windowAsked([
      bookingWindowsProvider.overrideWithValue(const BookingWindows(reminderLookahead: Duration(days: 3))),
    ]);
    expect(from, DateTime.utc(2026, 10, 31));
    expect(to, DateTime.utc(2026, 11, 4), reason: 'three days ahead, read as whole days: one day past the horizon');
  });

  test('settings that cannot be read keep the registry default, never an empty window', () async {
    final (from, to) = await windowAsked([activeSettingsProvider.overrideWithValue(null)]);
    expect(SettingDefaults.bookingCheckInReminderLookaheadDays, 7);
    expect(to.difference(from), const Duration(days: 8));
  });
}
