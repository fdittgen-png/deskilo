// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/backend/backend_settings.dart';
import '../../../core/backend/context_client_providers.dart';
import '../../../core/cache/cache_store.dart';
import '../../../core/data/read_to_end.dart';
import '../../../core/files/file_saver.dart';
import '../../../core/instance/schema_compatibility.dart';
import '../../../core/places/place_class_span.dart';
import '../../../core/roles/audience_roles.dart';
import '../../../core/settings/booking_windows.dart';
import '../../../core/storage/booking_intent_store.dart';
import '../../../core/time/calendar_days.dart';
import '../../../core/time/clock.dart';
import '../../plan/providers/floor_plan_providers.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/booking_recovery.dart';
import '../application/save_calendar_file.dart';
import '../data/context_reservation_repository.dart';
import '../data/supabase_booking_price_reads.dart';
import '../data/supabase_series_previewer.dart';
import '../domain/booking_intent.dart';
import '../domain/booking_price.dart';
import '../domain/my_reservations.dart';
import '../domain/reservation.dart';
import '../domain/reservation_repository.dart';
import '../domain/series_preview.dart';

export '../../workspace/providers/business_date_provider.dart'
    show businessDateOfProvider;
export 'my_reservations_providers.dart';

part 'reservation_providers.g.dart';

@Riverpod(keepAlive: true)
ReservationRepository reservationRepository(Ref ref) =>
    ContextReservationRepository(
      ref.watch(selectedWorkspaceClientProvider),
      ref.watch(cacheStoreProvider),
      // #2561 C1 — the window read runs on the workspace context and its
      // verified host's client; the other methods migrate with #2564.
      context: () => ref.read(workspaceContextProvider.future),
      clientFor: (id) => ref.read(workspaceClientProvider(id)),
      waits: (id) => ref.read(waitsToBeLetInProvider(id)),
    );

/// #2575 — which dates of a series would book, asked on the selected
/// workspace's own server before the person submits. Demo overrides it.
final seriesPreviewerProvider = Provider<SeriesPreviewer>(
  (ref) => SupabaseSeriesPreviewer(ref.watch(selectedWorkspaceClientProvider)),
);

/// #1855 — where a booking intent is valid: this account on this server.
/// Read at use, never captured: a later login or server switch reads its
/// own ledger. Tests and Demo override it with a fixed scope.
@riverpod
BookingIntentScope bookingIntentScope(Ref ref) {
  // #2564 O2 -- this account on the selected workspace's own host.
  final client = ref.watch(selectedWorkspaceClientProvider);
  return BookingIntentScope(
    account: client.auth.currentUser?.id ?? '',
    origin: client.rest.url,
  );
}

/// #1855 — the interrupted-booking command: durable intent, own-result
/// lookup, resume with the original request.
@riverpod
BookingRecovery bookingRecovery(Ref ref) => BookingRecovery(
  reservations: ref.watch(reservationRepositoryProvider),
  store: ref.watch(bookingIntentStoreProvider),
  scope: ref.watch(bookingIntentScopeProvider),
  clock: ref.watch(clockProvider),
  schemaVersion: requiredSchemaVersion,
);

/// #1855 — the bookings this device confirmed in the active workspace
/// whose answer it never read, oldest first. Empty is the normal state.
@riverpod
Future<List<BookingIntent>> unresolvedBookingIntents(Ref ref) async {
  // Watched before the await: a dependency registered on the far side of
  // the gap meets a disposed Ref (provider_watch_before_await lint).
  final recovery = ref.watch(bookingRecoveryProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const [];
  return recovery.unresolved(workspaceId: workspaceId);
}

/// Reservations of the active workspace intersecting the given LOCAL day
/// (keyed 'yyyy-MM-dd'). Local, not UTC: the user thinks in wall-clock
/// days, and a UTC window shifts the visible day east/west of UTC (#119).
@riverpod
Future<List<Reservation>> reservationsForDay(Ref ref, String dayKey) async {
  final repository = ref.watch(reservationRepositoryProvider);
  final at = _midnightOf(ref);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const [];
  final parts = dayKey.split('-').map(int.parse).toList();
  final from = at(parts[0], parts[1], parts[2]);
  final to = at(parts[0], parts[1], parts[2] + 1);
  return repository.fetchWindow(workspaceId, from: from, to: to);
}

/// My reserved (not yet checked-in) bookings starting within the reminder
/// lookahead (`booking.check_in_reminder_lookahead_days`; its default while the
/// settings cannot be read) — feeds the local check-in reminders (spec §4.3).
@riverpod
Future<List<Reservation>> myUpcomingReservations(Ref ref) async {
  final lookahead = ref.watch(bookingWindowsProvider).reminderLookahead;
  final repository = ref.watch(reservationRepositoryProvider);
  final memberAnswer = ref.watch(myMemberProvider.future)..ignore();
  final clock = ref.read(clockProvider);
  final workspaceId = await currentWorkspaceId(ref);
  final member = await memberAnswer;
  if (workspaceId == null || member == null) return const [];
  final now = clock.now();
  final horizon = now.add(lookahead);
  // #3102 — whole days, so every read of one day asks for the same window
  // (and the same cache entry); `now` and the horizon are applied to the
  // rows instead. The window ends one day past the horizon's day.
  final day = DateTime.utc(now.toUtc().year, now.toUtc().month, now.toUtc().day);
  final window = await repository.fetchWindow(
        workspaceId,
        from: day,
        to: addCalendarDays(day.add(lookahead), 1),
      );
  return window
      .where((r) =>
          r.memberId == member.id &&
          r.status == ReservationStatus.reserved &&
          r.startsAt.isAfter(now) &&
          r.startsAt.isBefore(horizon))
      .toList();
}

/// Reservations of the active workspace intersecting the given LOCAL
/// month (keyed 'yyyy-MM'). See [reservationsForDay] for why local (#119):
/// a UTC key turned the July calendar into a June query east of UTC.
@riverpod
Future<List<Reservation>> reservationsForMonth(Ref ref, String monthKey) async {
  final repository = ref.watch(reservationRepositoryProvider);
  final at = _midnightOf(ref);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const [];
  final parts = monthKey.split('-').map(int.parse).toList();
  final from = at(parts[0], parts[1], 1);
  final to = at(parts[0], parts[1] + 1, 1);
  return repository.fetchWindow(workspaceId, from: from, to: to);
}

/// Canonical family key for [reservationsForMonth] — the month of the
/// calendar [date] (a picked day, the shown month), never UTC (#119).
String monthKeyOf(DateTime date) => yearMonth(date.year, date.month);

/// Canonical family key for [reservationsForDay] — the calendar [date].
String dayKeyOf(DateTime date) => isoDay(date);

/// #3659 — the midnight of a day on the business's calendar (its context);
/// the device's only until the context is read.
DateTime Function(int year, int month, int day) _midnightOf(Ref ref) {
  // The calendar alone, compared by value: a context captured anew for
  // something else reads no booking again.
  final calendar = ref.watch(readyWorkspaceContextProvider.select((c) => c?.calendar));
  return calendar == null ? DateTime.new : calendar.at;
}

/// The [reservationsForDay] keys a half-open window `[start, end)` touches —
/// one when it stays inside a device day, two when it straddles the local
/// midnight. A workspace-clock day window (day-based granularity) starts on
/// the previous device date when the device sits west of the workspace, so a
/// full-day booking lands under the OTHER key; a surface that reads only
/// `dayKeyOf(start)` misses it (the bug where a reservation showed on the
/// Plan tab but not the Reserve hub). Fetch both and merge.
@visibleForTesting
List<String> dayKeysForWindow(
  DateTime start,
  DateTime end,
  DateTime Function(DateTime instant) dateOf,
) {
  final startKey = dayKeyOf(dateOf(start));
  final endKey =
      dayKeyOf(dateOf(end.subtract(const Duration(microseconds: 1))));
  return startKey == endKey ? [startKey] : [startKey, endKey];
}

/// Reservations overlapping the (possibly day-straddling) window,
/// fetched per day key and MERGED BY ID (maintainability audit: three
/// surfaces open-coded this merge and one skipped the dedup, double-
/// counting a booking that surfaces under both keys). Watches the day
/// providers, so callers rebuild when a day refreshes.
List<Reservation> reservationsAcrossWindow(
  WidgetRef ref,
  DateTime start,
  DateTime end,
) {
  final byId = <String, Reservation>{};
  for (final key
      in dayKeysForWindow(start, end, ref.watch(businessDateOfProvider))) {
    for (final r in ref.watch(reservationsForDayProvider(key)).value ??
        const <Reservation>[]) {
      byId[r.id] = r;
    }
  }
  return byId.values.toList();
}

/// #1848 — whether a day read of the window failed with nothing to show: such
/// a window is unavailable, never an empty one (drawing every seat free).
bool reservationsUnavailableAcrossWindow(
  WidgetRef ref,
  DateTime start,
  DateTime end,
) {
  var failed = false;
  for (final key
      in dayKeysForWindow(start, end, ref.watch(businessDateOfProvider))) {
    final read = ref.watch(reservationsForDayProvider(key));
    failed |= read.hasError && !read.hasValue;
  }
  return failed;
}

/// Reads the window's day keys again (the retry of an unavailable window).
void retryReservationsAcrossWindow(WidgetRef ref, DateTime start, DateTime end) {
  for (final key
      in dayKeysForWindow(start, end, ref.read(businessDateOfProvider))) {
    ref.invalidate(reservationsForDayProvider(key));
  }
}

/// Which server the bookings are on: a reservation id is unique to a
/// backend, so the two together identify the booking wherever a calendar
/// file is imported — and only a digest of them ever leaves the device.
final installationProvider = FutureProvider<String>((ref) async {
  final host = (await ref.watch(activeBackendProvider.future)).host.trim();
  return host.isEmpty ? 'deskilo' : host;
}, name: 'installationProvider');

/// #1643 — the calendar-file command, wired to the seams it needs so the
/// button that asks for a file resolves no repository of its own.
///
/// Kept alive: the command holds closures that read providers through
/// this `ref` when the member taps Save, long after the preview future
/// completed — an auto-disposed provider would have thrown by then.
@Riverpod(keepAlive: true)
Future<CalendarFiles> calendarFiles(Ref ref) async {
  // Every watch before the first await, so a rebuild follows all of them.
  final reservations = ref.watch(reservationRepositoryProvider);
  final clock = ref.watch(clockProvider);
  final write = ref.watch(fileSaverProvider);
  final installation = await ref.watch(installationProvider.future);
  return CalendarFiles(
    reservations: reservations,
    clock: clock,
    installation: installation,
    targetNames: () => ref.read(targetNamesProvider.future),
    workspaceName: () async =>
        (await ref.read(currentWorkspaceProvider.future))?.name ?? '',
    write: write,
  );
}

/// #2575 -- the members another feature may name as an audience: the
/// workspace's member names. Put in the scope's overrides by the composition
/// root.
final audienceMembersFromReservations = audienceMembersProvider.overrideWith(
  (ref) => ref.watch(memberNamesProvider).value ?? const {},
);

/// #2578 — the place names a list of bookings shows (seat, office, level by
/// id), read from the plan once for the active workspace.
@riverpod
Future<Map<String, String>> bookingTargetNames(Ref ref) =>
    ref.watch(targetNamesProvider.future);

/// The level each bookable place stands on (seat, desk, office by id), read
/// from the plan once for the active workspace.
@riverpod
Future<Map<String, String>> bookingTargetLevels(Ref ref) =>
    ref.watch(targetLevelsProvider.future);

/// The name of level [levelId], or null when the plan has no such level.
@riverpod
Future<String?> bookingLevelName(Ref ref, String levelId) async =>
    (await ref.watch(levelsProvider.future))
        .where((l) => l.id == levelId)
        .firstOrNull
        ?.name;

// #2578 — the reservations behind a capacity figure: every booking of the
// active workspace in the whole months [fromMonth, toMonth] on the local
// calendar, as the row policies let the reader see them.
/// The first day of `YYYY-MM`, or null when [month] is not one.
DateTime? _monthStart(String month) {
  final m = RegExp(r'^(\d{4})-(0[1-9]|1[0-2])$').firstMatch(month);
  return m == null
      ? null
      : DateTime(int.parse(m.group(1)!), int.parse(m.group(2)!));
}

/// The bookings of the months, earliest first; empty for a malformed
/// period or a [toMonth] before [fromMonth].
@riverpod
Future<List<Reservation>> periodReservations(
  Ref ref,
  String fromMonth,
  String toMonth,
) async {
  final repository = ref.watch(reservationRepositoryProvider);
  final workspaceId = await currentWorkspaceId(ref);
  final from = _monthStart(fromMonth);
  final last = _monthStart(toMonth);
  if (workspaceId == null ||
      from == null ||
      last == null ||
      last.isBefore(from)) {
    return const [];
  }
  final to = DateTime(last.year, last.month + 1);
  final rows = await repository.fetchWindow(workspaceId, from: from, to: to);
  return [...rows]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
}

/// The bookings of the months on level [levelId] only: a whole-level
/// booking of it, or one of a place standing on it. A place the plan no
/// longer places on a level is left out, never guessed.
@riverpod
Future<List<Reservation>> levelPeriodReservations(
  Ref ref,
  String fromMonth,
  String toMonth,
  String levelId,
) async {
  // Asked before the wait: whoever turns the pages of the period has left this one before its rows are here.
  final levelsAnswer = ref.watch(bookingTargetLevelsProvider.future)..ignore();
  final rows = await ref.watch(
    periodReservationsProvider(fromMonth, toMonth).future,
  );
  final levels = await levelsAnswer;
  return [
    for (final r in rows)
      if ((r.levelId ?? levels[r.seatId ?? r.deskId ?? r.officeId ?? '']) ==
          levelId)
        r,
  ];
}

// #2553 -- kept beside the workspace context it reads; the rest of My
// reservations lives in my_reservations_providers.dart.

/// The hosts My reservations reads. By default the selected workspace's
/// host alone; the composition root replaces it with every workspace my
/// personal account names (`myReservationsSourcesFromMe`).
@riverpod
Future<List<MyReservationsSource>> myReservationsSources(Ref ref) async {
  final selected = ref.watch(selectedWorkspaceHostProvider);
  final context = await ref.watch(workspaceContextProvider.future);
  if (context == null) return const [];
  final target = context.target;
  return [
    MyReservationsSource(
      installationId: target.installationId,
      workspaceIds: [target.workspaceId],
      hostedHere: selected == null || selected.workspaceId != target.workspaceId,
    ),
  ];
}

// #3843 — the prices of a period's bookings, read once per period: the read
// costs the server a pass over each member's months (#3967), so a refused or
// failed read is shown as no price, never asked again by itself.
/// The price read; the Demo and the tests replace it.
final bookingPriceReadsProvider = Provider<BookingPriceReads>(
  (ref) =>
      SupabaseBookingPriceReads(ref.watch(selectedWorkspaceClientProvider)),
);

/// The period a price read covers.
typedef BookingPricePeriod = ({String workspaceId, DateTime from, DateTime to});

/// The prices of the period's bookings, by booking.
final bookingPricesProvider = FutureProvider.autoDispose
    .family<Map<String, BookingPrice>, BookingPricePeriod>((ref, period) async {
      final prices = await ref
          .watch(bookingPriceReadsProvider)
          .prices(period.workspaceId, from: period.from, to: period.to);
      return {for (final p in prices) p.reservationId: p};
    }, retry: (_, _) => null, name: 'bookingPricesProvider');

/// #4690 1b -- who reads the classes that hold placed rooms; nothing until the app wires the server
/// (app/session_wiring.dart placeClassSpansFromApp).
final placeClassSpansReaderProvider = Provider<PlaceClassSpansReader>((ref) => const NoPlaceClassSpans());

/// The window a class read covers.
typedef _PlaceClassWindow = ({String workspaceId, DateTime from, DateTime to});

/// The classes on placed rooms in a window: one read per window, never per seat; a failed read shows none.
final placeClassSpansProvider = FutureProvider.autoDispose.family<List<PlaceClassSpan>, _PlaceClassWindow>(
  (ref, w) => ref.watch(placeClassSpansReaderProvider).spans(w.workspaceId, from: w.from, to: w.to),
  retry: (_, _) => null,
  name: 'placeClassSpansProvider',
);

/// #4795 slice 6 -- the seats, rooms and parking slots of every level of the business, by id: what kind of place a
/// booking of the period's list books. Held until the plan of each level is asked for.
final periodPlaceSeatsProvider = FutureProvider.autoDispose((ref) => readToEnd(ref, () async {
  final levels = await ref.watch(levelsProvider.future);
  final plans = await Future.wait([for (final level in levels) ref.watch(floorPlanProvider(level.id).future)]);
  return {for (final plan in plans) for (final seat in plan.seats) seat.id: seat};
}), name: 'periodPlaceSeatsProvider');
