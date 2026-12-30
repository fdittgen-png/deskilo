// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The availability screen persists open weekdays (never none), the booking
// granularity and working hours (0032).
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/core/ui/kit/radio_row.dart';
import 'package:deskilo/features/workspace/domain/booking_granularity.dart';
import 'package:deskilo/features/workspace/domain/booking_policies.dart';
import 'package:deskilo/features/workspace/domain/closure_day.dart';
import 'package:deskilo/features/workspace/domain/work_hours_provenance.dart';
import 'package:deskilo/features/workspace/presentation/screens/availability_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

/// Seed the fake BEFORE pumping — the providers cache their first read.
Future<FakeWorkspaceRepository> pumpAvailability(
  WidgetTester tester, {
  FakeWorkspaceRepository? workspace,
  Clock? clock,
}) async {
  workspace ??= FakeWorkspaceRepository.withWorkspace();
  // The 0032 granularity radios outgrew the 800×600 default surface;
  // a taller one keeps the closure-day section hit-testable (#624 grew
  // the policies section by the outside-hours control).
  await tester.binding.setSurfaceSize(const Size(800, 2700));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(workspace: workspace, clock: clock),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final context = tester.element(find.byType(Scaffold).first);
  unawaited(GoRouter.of(context).push('/availability'));
  await tester.pumpAndSettle();
  return workspace;
}

/// A workspace whose policies read can be made to fail.
class _FlakyPolicies extends FakeWorkspaceRepository {
  _FlakyPolicies() : super.withWorkspace();

  bool failRead = false;

  @override
  Future<BookingPolicies> fetchBookingPolicies(String workspaceId) async {
    if (failRead) throw StateError('policies unreadable');
    return super.fetchBookingPolicies(workspaceId);
  }
}

// test-inventory: structure is the invariant — the reads are each control's
// selected value (the granularity and outside-hours radio groups, the policy
// switches) and the seven weekday chips: what the screen shows and saves.
void main() {
  testWidgets('renders seven weekday chips reflecting the open weekdays',
      (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..openWeekdays['ws-1'] = [1, 2, 3];
    await pumpAvailability(tester, workspace: workspace);

    expect(find.byType(FilterChip), findsNWidgets(7));

    bool selectedOf(String label) => tester
        .widget<FilterChip>(
          find.ancestor(
            of: find.text(label),
            matching: find.byType(FilterChip),
          ),
        )
        .selected;
    expect(selectedOf('Mon'), isTrue);
    expect(selectedOf('Tue'), isTrue);
    expect(selectedOf('Wed'), isTrue);
    expect(selectedOf('Thu'), isFalse);
    expect(selectedOf('Fri'), isFalse);
    expect(selectedOf('Sat'), isFalse);
    expect(selectedOf('Sun'), isFalse);
  });

  testWidgets('the working hours name the day from which a whole day uses two half-days', (tester) async {
    final row = find.byKey(const ValueKey('availability-whole-day-rule'));
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.workspaces[0] = workspace.workspaces[0].copyWith(wholeDayCountsTwoFrom: DateTime(2027, 2));
    await pumpAvailability(tester, workspace: workspace);
    expect(tester.widget<Text>(row).data, contains('Feb 1, 2027'));
  });

  testWidgets('a business that has the rule from its beginning, or books by the hour, reads no day', (tester) async {
    final row = find.byKey(const ValueKey('availability-whole-day-rule'));
    final since = FakeWorkspaceRepository.withWorkspace();
    since.workspaces[0] = since.workspaces[0].copyWith(wholeDayCountsTwoFrom: DateTime(2000));
    await pumpAvailability(tester, workspace: since);
    expect(row, findsNothing);
    await tester.pumpWidget(const SizedBox());

    final hourly = FakeWorkspaceRepository.withWorkspace();
    hourly.workspaces[0] = hourly.workspaces[0].copyWith(wholeDayCountsTwoFrom: DateTime(2027, 2));
    hourly.bookingGranularities['ws-1'] = BookingGranularity.hours;
    await pumpAvailability(tester, workspace: hourly);
    expect(row, findsNothing);
  });

  testWidgets('toggling a chip persists the new open-weekday set',
      (tester) async {
    final workspace = await pumpAvailability(tester);

    await tester.tap(find.text('Sat'));
    await tester.pumpAndSettle();
    expect(workspace.openWeekdays['ws-1'], [1, 2, 3, 4, 5, 6]);

    await tester.tap(find.text('Mon'));
    await tester.pumpAndSettle();
    expect(workspace.openWeekdays['ws-1'], [2, 3, 4, 5, 6]);
  });

  testWidgets('the last open weekday cannot be unchecked', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..openWeekdays['ws-1'] = [3];
    await pumpAvailability(tester, workspace: workspace);

    await tester.tap(find.text('Wed'));
    await tester.pump();

    expect(
      find.text('At least one weekday must stay open.'),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
    expect(workspace.openWeekdays['ws-1'], [3]);
  });

  testWidgets(
      'granularity renders every option (0032) with flexible preselected',
      (tester) async {
    await pumpAvailability(tester);

    expect(find.text('Booking granularity'), findsOneWidget);
    // #2313 — one dropdown: the choice shows in the field.
    expect(_chosen('Free time period'), findsOneWidget);
    await tester.ensureVisible(find.byKey(_grid));
    await tester.tap(find.byKey(_grid));
    await tester.pumpAndSettle();
    for (final option in const [
      '5-minute slots', '15-minute slots', '30-minute slots', '1-hour slots',
      'Half days (morning & afternoon)', 'Full days only',
    ]) {
      expect(find.text(option), findsOneWidget, reason: option);
    }
  });

  testWidgets('picking a minute slot persists that granularity (0032)',
      (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    await pumpAvailability(tester, workspace: workspace);

    await _pick(tester, '30-minute slots');

    expect(
      workspace.bookingGranularities['ws-1'],
      BookingGranularity.minutes30,
    );

    await _pick(tester, 'Full days only');

    expect(
      workspace.bookingGranularities['ws-1'],
      BookingGranularity.fullDay,
    );
  });

  testWidgets(
      'switching to half days persists it and keeps the open weekdays',
      (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..openWeekdays['ws-1'] = [1, 3, 5];
    await pumpAvailability(tester, workspace: workspace);

    await _pick(tester, 'Half days (morning & afternoon)');

    expect(
      workspace.bookingGranularities['ws-1'],
      BookingGranularity.halfDay,
    );
    // The granularity write must not clobber the other booking_rules keys.
    expect(workspace.openWeekdays['ws-1'], [1, 3, 5]);
    expect(_chosen('Half days (morning & afternoon)'), findsOneWidget);

    // And back to flexible.
    await _pick(tester, 'Free time period');
    expect(
      workspace.bookingGranularities['ws-1'],
      BookingGranularity.flexible,
    );
  });

  testWidgets('the hours option and the working-hours section render '
      'with the 8:00-17:00 defaults (#446)', (tester) async {
    await pumpAvailability(tester);

    await tester.ensureVisible(find.byKey(_grid));
    await tester.tap(find.byKey(_grid));
    await tester.pumpAndSettle();
    expect(find.text('Real hours (exact from–to, half/full days as shortcuts)'),
        findsOneWidget);
    await tester.tapAt(Offset.zero); // close the menu
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Working hours'));
    expect(find.text('Working hours'), findsOneWidget);
    expect(find.byKey(const ValueKey('work-hours-start')), findsOneWidget);
    expect(find.byKey(const ValueKey('work-hours-boundary')), findsOneWidget);
    expect(find.byKey(const ValueKey('work-hours-end')), findsOneWidget);
    // The billing hour counts only appear under the hours granularity.
    expect(find.byKey(const ValueKey('work-hours-half-day-hours')),
        findsNothing);
  });

  testWidgets('under hours granularity the billing hour counts appear and '
      'the dropdown persists half_day_hours (#446)', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..bookingGranularities['ws-1'] = BookingGranularity.hours;
    await pumpAvailability(tester, workspace: workspace);

    final halfTile = find.byKey(const ValueKey('work-hours-half-day-hours'));
    await tester.ensureVisible(halfTile);
    expect(find.byKey(const ValueKey('work-hours-full-day-hours')),
        findsOneWidget);

    await tester.tap(
      find.descendant(of: halfTile, matching: find.byType(DropdownButton<int>)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('6 h').last);
    await tester.pumpAndSettle();

    expect(workspace.workHours['ws-1']?.halfDayHours, 6);
    // The write must preserve the rest of the working day.
    expect(workspace.workHours['ws-1']?.startMinutes, 8 * 60);
    expect(workspace.workHours['ws-1']?.endMinutes, 17 * 60);
  });

  testWidgets('closure days render with localized date and reason',
      (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..closureDays.addAll([
        ClosureDay(
          id: 'closure-a',
          workspaceId: 'ws-1',
          day: DateTime(2026, 12, 24),
          reason: 'Christmas Eve',
        ),
        ClosureDay(
          id: 'closure-b',
          workspaceId: 'ws-1',
          day: DateTime(2026, 8, 15),
          reason: '',
        ),
      ]);
    await pumpAvailability(tester, workspace: workspace);

    await tester.scrollUntilVisible(find.text('December 24, 2026'), 200,
        scrollable: find.descendant(of: find.byType(AvailabilityScreen), matching: find.byType(Scrollable)).first);
    await tester.pumpAndSettle();
    expect(find.text('December 24, 2026'), findsOneWidget);
    expect(find.text('Christmas Eve'), findsOneWidget);
    expect(find.text('August 15, 2026'), findsOneWidget);
    expect(find.text('No closure days.'), findsNothing);
  });

  testWidgets('deleting a closure day removes it', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..closureDays.add(
        ClosureDay(
          id: 'closure-a',
          workspaceId: 'ws-1',
          day: DateTime(2026, 12, 24),
          reason: 'Christmas Eve',
        ),
      );
    await pumpAvailability(tester, workspace: workspace);

    // #1281 added the legend-profile choice above the closure list, so
    // the delete control starts below the fold. Scrolled to, not
    // tapped blind: a missed tap here read as "the delete did nothing".
    await tester.ensureVisible(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();

    expect(workspace.closureDays, isEmpty);
    expect(find.text('December 24, 2026'), findsNothing);
    expect(find.text('No closure days.'), findsOneWidget);
  });

  testWidgets('adding a closure day via picker and reason dialog persists it, just after midnight on the new day',
      (tester) async {
    // ten past midnight in Paris; as a moment in UTC it is still the day before
    final workspace = await pumpAvailability(tester, clock: FixedClock(DateTime.utc(2026, 12, 31, 23, 10)));

    await tester.ensureVisible(find.byKey(const ValueKey('availability-add-closure')));
    await tester.tap(find.byKey(const ValueKey('availability-add-closure')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK')); // accept today in the date picker
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Deep clean');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final created = workspace.closureDays.single;
    expect(created.workspaceId, 'ws-1');
    expect(created.day, DateTime(2027));
    expect(created.reason, 'Deep clean');
    expect(find.text('Deep clean'), findsOneWidget);
  });

  testWidgets('#600 — the booking-policy switches render OFF, toggling '
      'one persists its booking_rules key', (tester) async {
    final workspace = await pumpAvailability(tester);

    final pastSwitch = find.byKey(const Key('policy-allow-past'));
    await tester.ensureVisible(pastSwitch);
    expect(tester.widget<SwitchListTile>(pastSwitch).value, isFalse);

    await tester.tap(pastSwitch);
    await tester.pumpAndSettle();
    expect(
      workspace.bookingPolicies['ws-1']?.allowPastBookings,
      isTrue,
      reason: 'the toggle writes allow_past_bookings',
    );
    expect(tester.widget<SwitchListTile>(pastSwitch).value, isTrue);

    final adminSwitch = find.byKey(const Key('policy-admin-checkout'));
    await tester.ensureVisible(adminSwitch);
    await tester.tap(adminSwitch);
    await tester.pumpAndSettle();
    expect(workspace.bookingPolicies['ws-1']?.adminCheckOut, isTrue);
    // #634: the grid switch is gone — its question is the outside-hours
    // mode's now, and the section shows no such switch any more.
    expect(find.byKey(const Key('policy-grid-hours')), findsNothing);
    expect(workspace.bookingPolicies['ws-1']?.outsideHoursMode,
        OutsideHoursMode.charged);
  });

  testWidgets('#600 — the bookingPolicies flag OFF hides the section',
      (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace(
      featureFlags: {'bookingPolicies': false},
    );
    await pumpAvailability(tester, workspace: workspace);
    expect(find.byKey(const Key('policy-allow-past')), findsNothing);
    expect(find.byKey(const Key('policy-grid-hours')), findsNothing);
    // #624: the outside-hours control lives in the same section.
    expect(find.byKey(const Key('policy-outside-hours')), findsNothing);
    // #628: so does the simultaneous-reservations stepper.
    expect(find.byKey(const Key('policy-simultaneous')), findsNothing);
    // #649: and the three numeric limits.
    expect(find.byKey(const Key('policy-horizon')), findsNothing);
    expect(find.byKey(const Key('policy-min-duration')), findsNothing);
    expect(find.byKey(const Key('policy-max-duration')), findsNothing);
  });

  testWidgets('#649 — the three limits show the SERVER defaults before '
      'anything is stored, and each writes its own booking_rules key',
      (tester) async {
    final workspace = await pumpAvailability(tester);

    // An untouched workspace has no key at all: what the screen shows is
    // a mirror of what enforce_booking_rules coalesces to.
    for (final (key, expected) in [
      ('policy-horizon', '90 days'),
      ('policy-min-duration', '30 minutes'),
      ('policy-max-duration', '24 hours'),
    ]) {
      final tile = find.byKey(Key(key));
      await tester.ensureVisible(tile);
      expect(find.descendant(of: tile, matching: find.text(expected)),
          findsOneWidget,
          reason: '$key must show the server fallback');
    }
    expect(workspace.bookingPolicies['ws-1'], isNull,
        reason: 'showing a default must not write it');

    // Each dropdown writes only its own key.
    await tester.ensureVisible(find.byKey(const Key('policy-horizon')));
    await tester.tap(find.byKey(const Key('policy-horizon-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('30 days').last);
    await tester.pumpAndSettle();
    expect(workspace.bookingPolicies['ws-1']?.advanceHorizonDays, 30);
    // The merge-preserving write leaves the rest alone.
    expect(workspace.bookingPolicies['ws-1']?.minDurationMinutes, 30);
    expect(workspace.bookingPolicies['ws-1']?.maxDurationMinutes, 1440);
    expect(workspace.bookingPolicies['ws-1']?.outsideHoursMode,
        OutsideHoursMode.charged);

    await tester.ensureVisible(find.byKey(const Key('policy-min-duration')));
    await tester.tap(find.byKey(const Key('policy-min-duration-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2 hours').last);
    await tester.pumpAndSettle();
    expect(workspace.bookingPolicies['ws-1']?.minDurationMinutes, 120);
    expect(workspace.bookingPolicies['ws-1']?.advanceHorizonDays, 30,
        reason: 'the horizon written a moment ago must survive');
  });

  testWidgets('#4572 — the longest series shows the server default and a pick stores its key, the rest kept',
      (tester) async {
    final workspace = await pumpAvailability(tester);
    final tile = find.byKey(const Key('policy-series'));
    await tester.ensureVisible(tile);
    expect(find.descendant(of: tile, matching: find.text('180 days')), findsOneWidget);
    expect(workspace.bookingPolicies['ws-1'], isNull, reason: 'showing a default must not write it');

    // fixed frames: the menu's open and close animations end well within them
    await tester.tap(find.byKey(const Key('policy-series-dropdown')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('365 days').last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(workspace.bookingPolicies['ws-1']?.maxSeriesDays, 365);
    expect(workspace.bookingPolicies['ws-1']?.advanceHorizonDays, 90, reason: 'the horizon is left alone');
  });

  testWidgets('#649 — a minimum above the maximum is called out, because '
      'the server would silently refuse every booking', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.bookingPolicies['ws-1'] = const BookingPolicies(
      minDurationMinutes: 240,
      maxDurationMinutes: 60,
    );
    await pumpAvailability(tester, workspace: workspace);

    final warning = find.byKey(const Key('policy-duration-conflict'));
    await tester.ensureVisible(warning);
    expect(warning, findsOneWidget);

    // Coherent bounds say nothing.
    workspace.bookingPolicies['ws-1'] = const BookingPolicies();
    await pumpAvailability(tester, workspace: workspace);
    expect(find.byKey(const Key('policy-duration-conflict')), findsNothing);
  });

  testWidgets('#628 — the simultaneous-reservations stepper starts at 1 '
      'and stepping up writes the booking_rules key', (tester) async {
    final workspace = await pumpAvailability(tester);

    final stepper = find.byKey(const Key('policy-simultaneous'));
    await tester.ensureVisible(stepper);
    expect(
      workspace.bookingPolicies['ws-1'],
      isNull,
      reason: 'nothing written before the owner touches it',
    );
    // 1 = one place at a time, the historical behavior; there is
    // nothing below it, so the minus button is disabled.
    expect(
      tester
          .widget<IconButton>(
              find.byKey(const Key('policy-simultaneous-minus')))
          .onPressed,
      isNull,
    );

    await tester.tap(find.byKey(const Key('policy-simultaneous-plus')));
    await tester.pumpAndSettle();
    expect(
      workspace.bookingPolicies['ws-1']?.simultaneousReservations,
      2,
      reason: 'the stepper writes simultaneous_reservations',
    );
    // The other policy keys are untouched by the merge-preserving write.
    expect(workspace.bookingPolicies['ws-1']?.allowPastBookings, isFalse);
    expect(workspace.bookingPolicies['ws-1']?.outsideHoursMode,
        OutsideHoursMode.charged);

    await tester.tap(find.byKey(const Key('policy-simultaneous-plus')));
    await tester.pumpAndSettle();
    expect(workspace.bookingPolicies['ws-1']?.simultaneousReservations, 3);

    await tester.tap(find.byKey(const Key('policy-simultaneous-minus')));
    await tester.pumpAndSettle();
    expect(workspace.bookingPolicies['ws-1']?.simultaneousReservations, 2);
  });

  testWidgets('#634 — the outside-hours control offers FOUR options with '
      'Charged preselected, and each one writes its wire value',
      (tester) async {
    final workspace = await pumpAvailability(tester);

    final control = find.byKey(const Key('policy-outside-hours'));
    await tester.ensureVisible(control);
    expect(
      tester.widget<RadioGroup<OutsideHoursMode>>(control).groupValue,
      OutsideHoursMode.charged,
      reason: 'absent booking_rules key reads as charged',
    );
    // One row per mode — the four mutually exclusive answers.
    expect(
      find.descendant(
        of: control,
        matching: find.byType(RadioRow<OutsideHoursMode>),
      ),
      findsNWidgets(OutsideHoursMode.values.length),
    );
    // #634: the retired grid switch is not on the screen any more.
    expect(find.byKey(const Key('policy-grid-hours')), findsNothing);

    const rows = {
      'policy-outside-hours-off': OutsideHoursMode.off,
      'policy-outside-hours-walkup': OutsideHoursMode.walkupOnly,
      'policy-outside-hours-free': OutsideHoursMode.free,
      'policy-outside-hours-charged': OutsideHoursMode.charged,
    };
    for (final entry in rows.entries) {
      final row = find.byKey(Key(entry.key));
      await tester.ensureVisible(row);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(
        workspace.bookingPolicies['ws-1']?.outsideHoursMode,
        entry.value,
        reason: '${entry.key} must write ${entry.value.wire}',
      );
      expect(
        tester.widget<RadioGroup<OutsideHoursMode>>(control).groupValue,
        entry.value,
      );
    }
  });

  testWidgets('#634 — the four-option control lays out on a 360dp phone',
      (tester) async {
    // A SegmentedButton of four labels overflows here; the radio rows
    // must not. 360×3600: the narrowest supported width, tall enough to
    // hold the whole screen without scrolling into the assertion.
    await tester.binding.setSurfaceSize(const Size(360, 3600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final workspace = FakeWorkspaceRepository.withWorkspace();
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(workspace: workspace),
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(GoRouter.of(context).push('/availability'));
    await tester.pumpAndSettle();

    final control = find.byKey(const Key('policy-outside-hours'));
    await tester.ensureVisible(control);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'no overflow at 360dp');
    expect(tester.getSize(control).width, lessThanOrEqualTo(360.0));
  });

  group('#1307 S4 — where the working day came from, and the way back', () {
    const templateHours = WorkHours(
      startMinutes: 7 * 60,
      halfBoundaryMinutes: 13 * 60,
      endMinutes: 19 * 60,
      halfDayHours: 4,
      fullDayHours: 8,
    );

    Future<void> tapKey(WidgetTester tester, String key) async {
      final finder = find.byKey(ValueKey(key));
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('the product default says so and offers no reset',
        (tester) async {
      await pumpAvailability(tester);
      expect(find.byKey(const ValueKey('work-hours-provenance-productDefault')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('work-hours-reset-template')), findsNothing);
      expect(find.byKey(const ValueKey('work-hours-reset-default')), findsNothing);
    });

    testWidgets('a workspace edit over a template offers both resets, and each '
        'writes what it names', (tester) async {
      final workspace = FakeWorkspaceRepository.withWorkspace()
        ..workHoursProvenance['ws-1'] = const WorkHoursProvenance(
          origin: WorkHoursOrigin.workspace,
          templateName: 'Association',
          templateHours: templateHours,
        );
      await pumpAvailability(tester, workspace: workspace);
      expect(find.text('Workspace setting'), findsOneWidget);

      await tapKey(tester, 'work-hours-reset-template');
      expect(workspace.workHours['ws-1']?.startMinutes, 7 * 60);
      expect(workspace.workHours['ws-1']?.endMinutes, 19 * 60);

      await tapKey(tester, 'work-hours-reset-default');
      expect(workspace.workHoursResets, ['ws-1']);
      expect(find.byKey(const ValueKey('work-hours-provenance-productDefault')),
          findsOneWidget, reason: 're-asked after the reset');
    });

    testWidgets('hours that still match the template name it and offer only '
        'the product default', (tester) async {
      final workspace = FakeWorkspaceRepository.withWorkspace()
        ..workHoursProvenance['ws-1'] = const WorkHoursProvenance(
          origin: WorkHoursOrigin.template,
          templateName: 'Association',
          templateHours: templateHours,
        );
      await pumpAvailability(tester, workspace: workspace);
      expect(find.text('From template «Association»'), findsOneWidget);
      expect(find.byKey(const ValueKey('work-hours-reset-template')), findsNothing);
      expect(find.byKey(const ValueKey('work-hours-reset-default')), findsOneWidget);
    });
  });

  testWidgets('#3946 — a choice whose reload fails: the last value stays, the '
      'failure is said, the keyboard stays on the control, Try again clears it',
      (tester) async {
    final workspace = _FlakyPolicies();
    await pumpAvailability(tester, workspace: workspace);
    final control = find.byKey(const Key('policy-outside-hours'));
    await tester.ensureVisible(control);
    OutsideHoursMode shown() =>
        tester.widget<RadioGroup<OutsideHoursMode>>(control).groupValue!;
    expect(shown(), OutsideHoursMode.charged);
    expect(find.byKey(const ValueKey('read-failure')), findsNothing);

    // Charged is the last row: Up chooses Free, by keyboard.
    final charged = find.byKey(const Key('policy-outside-hours-charged'));
    final row = tester
        .widgetList<Focus>(
          find.descendant(of: charged, matching: find.byType(Focus)),
        )
        .map((f) => f.focusNode)
        .whereType<FocusNode>()
        .firstWhere((n) => n.canRequestFocus)
      ..requestFocus();
    await tester.pump();
    expect(row.hasPrimaryFocus, isTrue);
    workspace.failRead = true;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
    expect(control, findsOneWidget);
    expect(shown(), OutsideHoursMode.charged, reason: 'the last value stays');
    // The arrow moved the keyboard to the chosen row: it is still on the
    // group's control, not given up to the page.
    final focusContext = FocusManager.instance.primaryFocus?.context;
    expect(focusContext, isNotNull);
    expect(
      find.descendant(
        of: control,
        matching: find.byElementPredicate((e) => identical(e, focusContext)),
      ),
      findsOneWidget,
      reason: 'the keyboard stays on the control that was used',
    );

    workspace.failRead = false;
    // The failure is said at the top of the page: the person scrolls to it.
    await tester.ensureVisible(find.text('Try again'));
    await tester.pump();
    await tester.tap(find.text('Try again'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('read-failure')), findsNothing);
    expect(shown(), OutsideHoursMode.free);
  });
}

const _grid = ValueKey('availability-granularity');

/// The booking-grid dropdown showing [label] as its choice.
Finder _chosen(String label) =>
    find.descendant(of: find.byKey(_grid), matching: find.text(label));

/// Opens the booking-grid dropdown and picks [label] (#2313).
Future<void> _pick(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.byKey(_grid));
  await tester.tap(find.byKey(_grid));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}
