// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2597 W2 -- the booking-rule half of the in-memory workspace repository: the
// open weekdays, granularity, work hours, policies, limits, closure days and
// the default period, by the server's rules. A mixin composed into
// `FakeWorkspaceRepository`; its state fields keep their names, so no test
// changes.
import 'dart:async';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/features/workspace/domain/booking_granularity.dart';
import 'package:deskilo/features/workspace/domain/booking_policies.dart';
import 'package:deskilo/features/workspace/domain/booking_rules_repository.dart';
import 'package:deskilo/features/workspace/domain/closure_day.dart';
import 'package:deskilo/features/workspace/domain/public_holidays.dart';
import 'package:deskilo/features/workspace/domain/work_hours_provenance.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'demo_feature_gate.dart';
import 'demo_public_holidays.dart';
import 'demo_workspace_domain.dart';
import 'fake_workspace_state.dart';
import 'fixture_clock.dart';

mixin FakeBookingRules on FakeWorkspaceState implements BookingRulesRepository {
  final holidayImportCalls = <({
    HolidayImportScope scope,
    List<({DateTime day, String name, bool keep})> days,
    bool apply,
  })>[];

  /// ISO open weekdays (1=Mon..7=Sun) per workspace; Mon–Fri when unseeded.
  final Map<String, List<int>> openWeekdays = {};

  /// Booking granularity per workspace (#200); flexible when unseeded —
  /// stored beside [openWeekdays] like the separate booking_rules keys.
  final Map<String, BookingGranularity> bookingGranularities = {};

  /// The #600 policy switches per workspace; all OFF when unseeded.
  final Map<String, BookingPolicies> bookingPolicies = {};

  /// #1294 — the workspace's fallback default period, by workspace.
  final Map<String, String?> workspaceDefaultPeriods = {};

  /// Working day per workspace (#446); defaults like the real repo.
  final Map<String, WorkHours> workHours = {};

  /// #1307 S4 — provenance per workspace; unset reads as the product default.
  final workHoursProvenance = <String, WorkHoursProvenance>{};

  final workHoursResets = <String>[];

  /// One-off closure days across workspaces (#127).
  final List<ClosureDay> closureDays = [];

  /// #1274 — what `generate_closure_days` hands back. Tests seed this;
  /// the fake never recomputes the calendar.
  /// Null for the calendar of the country asked for, as the server reckons it.
  HolidayGeneration? holidayGeneration;

  /// Every generate call, in order, so a test can prove a preview did
  /// not write and an apply did.
  final holidayCalls =
      <({String country, int year, bool apply})>[];

  /// #2051 — months the fake treats as invoiced (`2026-07`), and every
  /// import call in order, so a test can prove which days were sent.
  final Set<String> invoicedMonths = {};

  @override
  Future<List<int>> fetchOpenWeekdays(String workspaceId) async =>
      List.of(openWeekdays[workspaceId] ?? const [1, 2, 3, 4, 5]);

  @override
  Future<void> setOpenWeekdays(String workspaceId, List<int> weekdays) async {
    openWeekdays[workspaceId] = List.of(weekdays);
  }

  @override
  Future<BookingGranularity> fetchBookingGranularity(
    String workspaceId,
  ) async =>
      bookingGranularities[workspaceId] ?? BookingGranularity.flexible;

  @override
  Future<void> setBookingGranularity(
    String workspaceId,
    BookingGranularity granularity,
  ) async {
    bookingGranularities[workspaceId] = granularity;
  }

  @override
  Future<WorkHours> fetchWorkHours(String workspaceId) async =>
      workHours[workspaceId] ?? WorkHours.defaults;

  /// Refuses another rule while [feature], the section of the page it stands in, is off; the stored rule goes on applying.
  void _requireRules(WorkspaceFeature feature, String workspaceId) => demoRequireFeature(this, feature,
      workspaceId: workspaceId, right: WorkspacePermission.workspaceSettings);

  @override
  Future<void> setWorkHours(String workspaceId, WorkHours hours) async {
    _requireRules(WorkspaceFeature.workingHours, workspaceId);
    workHours[workspaceId] = hours;
  }

  @override
  Future<WorkHoursProvenance> fetchWorkHoursProvenance(String workspaceId) async =>
      workHoursProvenance[workspaceId] ?? WorkHoursProvenance.productDefault;

  @override
  Future<void> resetWorkHoursToDefault(String workspaceId) async {
    workHoursResets.add(workspaceId);
    workHours.remove(workspaceId);
    workHoursProvenance[workspaceId] = WorkHoursProvenance.productDefault;
  }

  @override
  Future<BookingPolicies> fetchBookingPolicies(String workspaceId) async =>
      bookingPolicies[workspaceId] ?? const BookingPolicies();

  @override
  Future<void> setBookingPolicy(
    String workspaceId,
    String key, {
    required bool enabled,
  }) async {
    _requireRules(WorkspaceFeature.bookingPolicies, workspaceId);
    final p = bookingPolicies[workspaceId] ?? const BookingPolicies();
    bookingPolicies[workspaceId] = switch (key) {
      BookingPolicies.allowPastBookingsKey =>
        p.copyWith(allowPastBookings: enabled),
      // #634: grid_within_hours is read-only legacy — no writer.
      BookingPolicies.adminCheckOutKey => p.copyWith(adminCheckOut: enabled),
      _ => p,
    };
  }

  @override
  Future<void> setLegendProfile(
    String workspaceId,
    LegendProfile profile,
  ) async {
    _requireRules(WorkspaceFeature.bookingPolicies, workspaceId);
    final p = bookingPolicies[workspaceId] ?? const BookingPolicies();
    bookingPolicies[workspaceId] = p.copyWith(legendProfile: profile);
  }

  @override
  Future<void> setOutsideHoursMode(
    String workspaceId,
    OutsideHoursMode mode,
  ) async {
    _requireRules(WorkspaceFeature.bookingPolicies, workspaceId);
    final p = bookingPolicies[workspaceId] ?? const BookingPolicies();
    bookingPolicies[workspaceId] = p.copyWith(outsideHoursMode: mode);
  }

  @override
  Future<void> setSimultaneousReservations(
    String workspaceId,
    int value,
  ) async {
    _requireRules(WorkspaceFeature.bookingPolicies, workspaceId);
    final p = bookingPolicies[workspaceId] ?? const BookingPolicies();
    bookingPolicies[workspaceId] =
        p.copyWith(simultaneousReservations: value);
  }

  @override
  Future<void> setBookingLimit(
    String workspaceId,
    String key,
    int value,
  ) async {
    _requireRules(WorkspaceFeature.bookingPolicies, workspaceId);
    final p = bookingPolicies[workspaceId] ?? const BookingPolicies();
    bookingPolicies[workspaceId] = switch (key) {
      BookingPolicies.advanceHorizonDaysKey =>
        p.copyWith(advanceHorizonDays: value),
      BookingPolicies.minDurationMinutesKey =>
        p.copyWith(minDurationMinutes: value),
      BookingPolicies.maxDurationMinutesKey =>
        p.copyWith(maxDurationMinutes: value),
      BookingPolicies.maxSeriesDaysKey => p.copyWith(maxSeriesDays: value),
      _ => p,
    };
  }

  @override
  Future<List<ClosureDay>> fetchClosureDays(String workspaceId) async =>
      closureDays.where((c) => c.workspaceId == workspaceId).toList()
        ..sort((a, b) => a.day.compareTo(b.day));

  @override
  Future<ClosureDay> addClosureDay(
    String workspaceId,
    DateTime day,
    String reason,
  ) async {
    // unique (workspace_id, day) of closure_days
    if (_closureOn(workspaceId, day) != null) {
      throw const PostgrestException(message: 'a closure day exists on that day', code: PgCode.uniqueViolation);
    }
    final closure = ClosureDay(
      id: 'closure-${nextId++}',
      workspaceId: workspaceId,
      day: DateTime(day.year, day.month, day.day),
      reason: reason,
    );
    closureDays.add(closure);
    return closure;
  }

  @override
  Future<void> removeClosureDay(String closureDayId) async {
    closureDays.removeWhere((c) => c.id == closureDayId);
  }

  @override
  Future<HolidayGeneration> generateClosureDays(
    String workspaceId, {
    required String country,
    required int year,
    bool apply = false,
  }) async {
    holidayCalls.add((country: country, year: year, apply: apply));
    final seeded = holidayGeneration;
    final calendar = HolidayGeneration(
      days: [
        for (final d in seeded?.days ?? demoPublicHolidays(country, year))
          (day: d.day, key: d.key, locked: d.locked, present: d.present || _closureOn(workspaceId, d.day) != null),
      ],
      lockedMonths: seeded?.lockedMonths ?? const [],
      created: 0,
    );
    if (!apply) return calendar;
    _requireRules(WorkspaceFeature.publicHolidays, workspaceId);
    final created = calendar.creatable.toList();
    for (final d in created) {
      closureDays.add(ClosureDay(id: 'closure-${nextId++}', workspaceId: workspaceId, day: d.day, reason: d.key));
    }
    return HolidayGeneration(days: calendar.days, lockedMonths: calendar.lockedMonths, created: created.length);
  }

  @override
  Future<HolidayReimport> importClosureDays(
    String workspaceId, {
    required HolidayImportScope scope,
    required List<({DateTime day, String name, bool keep})> days,
    bool apply = false,
  }) async {
    // The rules of `import_closure_days_v2` (#2051, #5119).
    holidayImportCalls.add((scope: scope, days: List.of(days), apply: apply));
    String month(DateTime d) => yearMonth(d.year, d.month);
    final seen = <DateTime>{};
    final duplicates = <HolidayNamedDay>[];
    final listed = <({DateTime day, String name, bool keep})>[];
    for (final d in days) {
      seen.add(d.day) ? listed.add(d) : duplicates.add((day: d.day, key: d.name));
    }
    listed.sort((a, b) => a.day.compareTo(b.day));
    final scoped = [
      for (final c in closureDays)
        if (_inImportScope(c, workspaceId, scope)) c,
    ];
    final answer = <HolidayVerdict>[
      for (final d in listed)
        (
          day: d.day,
          key: d.name,
          locked: invoicedMonths.contains(month(d.day)),
          origin: _importOrigin(workspaceId, scope, d.day, d.name),
          previous: _closureOn(workspaceId, d.day)?.reason,
        ),
    ];
    final written = apply
        ? _applyImport(workspaceId, scope, answer, [for (final d in listed) d.keep])
        : (created: 0, updated: 0);
    return HolidayReimport(
      days: answer,
      lockedMonths: {
        for (final d in answer)
          if (d.locked) month(d.day),
      }.toList()
        ..sort(),
      created: written.created,
      updated: written.updated,
      removed: [
        for (final c in scoped)
          if (!seen.contains(c.day)) (day: c.day, key: c.reason),
      ]..sort((a, b) => a.day.compareTo(b.day)),
      duplicates: duplicates,
      lastRefreshedAt: scoped
          .map((c) => c.refreshedAt)
          .nonNulls
          .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a),
    );
  }

  bool _inImportScope(ClosureDay c, String workspaceId, HolidayImportScope scope) =>
      c.workspaceId == workspaceId &&
      c.source == scope.source &&
      c.sourceYear == scope.year &&
      c.sourceRegion == scope.region;

  ClosureDay? _closureOn(String workspaceId, DateTime day) => closureDays
      .where((c) => c.workspaceId == workspaceId && c.day == day)
      .firstOrNull;

  HolidayOrigin _importOrigin(
    String workspaceId,
    HolidayImportScope scope,
    DateTime day,
    String name,
  ) => switch (_closureOn(workspaceId, day)) {
    null => HolidayOrigin.fresh,
    ClosureDay(source: null) => HolidayOrigin.local,
    final c when _inImportScope(c, workspaceId, scope) =>
      c.reason == name ? HolidayOrigin.same : HolidayOrigin.changed,
    _ => HolidayOrigin.other,
  };

  /// Creates the kept new days, renames the kept changed days and confirms
  /// the days already imported. An invoiced month takes no new day and no
  /// new name; a day already there is still confirmed.
  ({int created, int updated}) _applyImport(
    String workspaceId,
    HolidayImportScope scope,
    List<HolidayVerdict> answer,
    List<bool> kept,
  ) {
    // The fixture instant: the demo and the tests read one clock.
    final now = kTestNow;
    var created = 0;
    var updated = 0;
    for (final (i, v) in answer.indexed) {
      final keep = kept[i] && !v.locked;
      final c = _closureOn(workspaceId, v.day);
      if (v.origin == HolidayOrigin.fresh && keep) {
        closureDays.add(ClosureDay(
          id: 'closure-${nextId++}',
          workspaceId: workspaceId,
          day: v.day,
          reason: v.key,
          source: scope.source,
          sourceYear: scope.year,
          sourceRegion: scope.region,
          refreshedAt: now,
        ));
        created++;
      } else if (c != null &&
          (v.origin == HolidayOrigin.same ||
              (v.origin == HolidayOrigin.changed && keep))) {
        closureDays[closureDays.indexOf(c)] =
            c.copyWith(reason: v.key, refreshedAt: now);
        if (v.origin == HolidayOrigin.changed) updated++;
      }
    }
    return (created: created, updated: updated);
  }

  @override
  Future<String?> fetchDefaultPeriod(String workspaceId) async =>
      workspaceDefaultPeriods[workspaceId];

  @override
  Future<void> setDefaultPeriod(String workspaceId, String? wire) async {
    workspaceDefaultPeriods[workspaceId] = (wire ?? '').isEmpty ? null : wire;
  }
}
