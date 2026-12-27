// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a lease is used and what ends with it, on the page of the lease: the week and the steps to another one, the way to the
// calendar, a read that failed, and the list after a notice or after a place was given back.
import 'dart:async';

import 'package:deskilo/core/demo/data/premises_lease_repository.dart';
import 'package:deskilo/core/demo/seed/demo_lease_seed.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/core/validation/pending_validation.dart';
import 'package:deskilo/features/money/domain/lease_use.dart';
import 'package:deskilo/features/money/domain/premises_lease.dart';
import 'package:deskilo/features/money/presentation/widgets/lease_date_button.dart';
import 'package:deskilo/features/money/presentation/widgets/premises_lease_after.dart';
import 'package:deskilo/features/money/presentation/widgets/premises_lease_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/premises_lease_use.dart';
import 'package:deskilo/features/money/providers/premises_lease_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _monday = DateTime(kTestNow.year, kTestNow.month, kTestNow.day - kTestNow.weekday + 1);
DateTime _at(int day, int hour) => DateTime.utc(_monday.year, _monday.month, _monday.day + day, hour);

final _yoga = LeaseStanding(title: 'Yoga', room: 'Yoga hall', place: 'Studio', startsAt: _at(1, 10), endsAt: _at(1, 11));
final _taken = LeaseStanding(place: 'Table 4', startsAt: _at(2, 9), endsAt: _at(2, 12));
final _ending = LeaseAfter(
  classes: [_yoga],
  bookings: [_taken],
  bookingsTotal: 72,
  weekly: [LeaseWeekly(title: 'Pilates', room: 'Yoga hall', place: 'Studio', start: DateTime(2031, 7, 7, 18), from: DateTime(2031, 7, 7))],
);

Finder _key(String k) => find.byKey(ValueKey(k));

/// The Demo's lease on a server that answers with [after], and fails its first [fails] reads of a week.
class _Leases extends FakePremisesLeaseRepository {
  _Leases({this.after, this.held = false, this.fails = 0}) : super(seedDemoLease(kTestNow).leases);

  final LeaseAfter? after;
  final bool held;
  int fails;
  final weeks = <DateTime>[];

  @override
  Future<LeaseUse> placesUse(String workspaceId, String leaseId, {required DateTime on}) async {
    weeks.add(on);
    if (fails-- > 0) throw StateError('no answer');
    final [studio, open, shared] = leases.single.places;
    final first = on == _monday;
    return LeaseUse(
      from: on,
      to: DateTime(on.year, on.month, on.day + 6),
      after: after ?? const LeaseAfter(),
      places: [
        LeasePlaceUse(kind: 'office', id: studio.id, path: studio.path, bookable: true, rooms: const ['Yoga hall'], classes: [if (first) _yoga]),
        LeasePlaceUse(kind: 'office', id: open.id, path: open.path, bookings: [if (first) _taken], bookingsTotal: first ? 60 : 0),
        LeasePlaceUse(kind: 'office', id: shared.id, path: shared.path, to: DateTime(on.year, on.month, on.day + 2)),
      ],
    );
  }

  @override
  Future<PremisesLease> giveNotice(String workspaceId, LeaseNoticeCommand command) async {
    if (held) throw PendingValidationException('event-1', said: after);
    return _with(await super.giveNotice(workspaceId, command));
  }

  @override
  Future<PremisesLease> saveLease(String workspaceId, LeaseDraft draft) async => _with(await super.saveLease(workspaceId, draft));

  /// [lease] as this server answers it.
  PremisesLease _with(PremisesLease lease) => PremisesLease(
    id: lease.id,
    revision: lease.revision,
    supplierId: lease.supplierId,
    supplierName: lease.supplierName,
    premises: lease.premises,
    startsOn: lease.startsOn,
    status: lease.status,
    places: lease.places,
    after: after,
  );
}

/// Opens the lease on [leases], where places are booked and so have a calendar only with [booked].
Future<void> _open(
  WidgetTester tester,
  _Leases leases, {
  bool manages = true,
  bool booked = true,
  Size size = const Size(420, 1600),
  double? textScale,
}) async {
  SharedPreferences.setMockInitialValues({});
  await pumpApp(
    tester,
    Scaffold(
      body: SingleChildScrollView(child: PremisesLeaseView(workspaceId: 'ws-1', currencyCode: 'EUR', canManage: manages)),
    ),
    overrides: [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(
          featureFlags: {
            'premisesLease': true,
            'scheduledExpenses': true,
            'services': true,
            'supplyExpenses': true,
            'placeBooking': booked,
          },
        ),
      ),
      premisesLeaseRepositoryProvider.overrideWithValue(leases),
    ],
    size: size,
    textScale: textScale,
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Fills in the notice and sends it.
Future<void> _giveNotice(WidgetTester tester) async {
  await _tap(tester, _key('lease-notice-demo-lease-premises'));
  final end = find.byWidgetPredicate((w) => w is LeaseDateButton && w.fieldKey == 'notice-end');
  tester.widget<LeaseDateButton>(end).onPicked(DateTime(kTestNow.year + 1, 6, 30));
  await tester.enterText(find.descendant(of: _key('notice-reason'), matching: find.byType(EditableText)), 'We move');
  await _tap(tester, _key('notice-save'));
}

void main() {
  testWidgets('without the right to change, the lease shows its week, a class, a booking and an unused place', (tester) async {
    final leases = _Leases();
    await _open(tester, leases, manages: false, booked: false);
    await _tap(tester, _key('lease-use-demo-lease-premises'));
    expect(leases.weeks, [_monday]);
    expect(find.textContaining('Yoga · Yoga hall'), findsOneWidget);
    expect(find.text('1 class room: Yoga hall'), findsOneWidget);
    expect(find.textContaining('Table 4'), findsOneWidget);
    expect(find.text('59 more are not listed.'), findsOneWidget);
    expect(find.text('Unused this week'), findsOneWidget);
    expect(find.textContaining(RegExp('^until ')), findsOneWidget, reason: 'one place is covered for a part of the week');
    expect(find.text('Show in the calendar'), findsNothing, reason: 'nobody opens a calendar without its places');
  });

  testWidgets('the help symbol beside the premises opens the section on the use of a lease', (tester) async {
    await _open(tester, _Leases(), manages: false);
    await _tap(tester, _key('lease-use-demo-lease-premises'));
    final symbol = find.byWidgetPredicate((w) => w is HelpDot && w.anchor == 'user.money.purchases.lease.use');
    expect(symbol, findsOneWidget);
    expect(find.byTooltip(tester.element(symbol).l10n.helpDotTooltipFor('How it is used')), findsOneWidget);
  });

  testWidgets('a step ahead reads that week and a step back the first one again; each place has a way to its calendar', (tester) async {
    final leases = _Leases();
    await _open(tester, leases);
    await _tap(tester, _key('lease-use-demo-lease-premises'));
    await _tap(tester, _key('lease-use-next'));
    final next = DateTime(_monday.year, _monday.month, _monday.day + 7);
    expect(leases.weeks, [_monday, next]);
    expect(find.text('Unused this week'), findsNWidgets(3));
    expect(find.text('Show in the calendar'), findsNWidgets(3));
    await _tap(tester, _key('lease-use-previous'));
    expect(find.textContaining('Yoga · Yoga hall'), findsOneWidget);
  });

  testWidgets('a read that failed says so and can be tried again', (tester) async {
    await _open(tester, _Leases(fails: 1));
    await _tap(tester, _key('lease-use-demo-lease-premises'));
    expect(find.text('Unused this week'), findsNothing);
    await _tap(tester, _key('inline-banner-action'));
    expect(find.text('Unused this week'), findsOneWidget);
  });

  testWidgets('at 320 px with text twice as large nothing is cut off, and the steps stay large enough to touch', (tester) async {
    final leases = _Leases(after: _ending);
    await _open(tester, leases, size: const Size(320, 640), textScale: 2);
    unawaited(showLeaseUseSheet(tester.element(find.byType(PremisesLeaseView)), 'ws-1', leases.leases.single));
    await tester.pumpAndSettle();
    expect(find.byType(LeaseAfterList, skipOffstage: false), findsOneWidget);
    expect(tester.takeException(), isNull);
    for (final step in ['lease-use-previous', 'lease-use-next']) {
      expect(tester.getSize(_key(step)).shortestSide, greaterThanOrEqualTo(48));
    }
  });

  testWidgets('a notice shows what ends with the lease and that nothing was cancelled; the list can be read again', (tester) async {
    await _open(tester, _Leases(after: _ending));
    await _giveNotice(tester);
    expect(_key('lease-after'), findsOneWidget);
    expect(find.textContaining('Nothing was cancelled and nobody was told'), findsOneWidget);
    expect(find.text('72 bookings'), findsOneWidget);
    expect(find.text('1 weekly class'), findsOneWidget);
    expect(find.textContaining('every Monday, '), findsOneWidget);
    expect(_key('lease-after-held'), findsNothing);
    Navigator.of(tester.element(_key('lease-after'))).pop();
    await tester.pumpAndSettle();
    await _tap(tester, _key('lease-use-demo-lease-premises'));
    expect(_key('lease-after'), findsOneWidget);
  });

  testWidgets('a notice that waits for a decision says so with the same list, and is not sent twice', (tester) async {
    await _open(tester, _Leases(after: _ending, held: true));
    await _giveNotice(tester);
    expect(_key('notice-save'), findsNothing);
    expect(_key('lease-after-held'), findsOneWidget);
    expect(find.text('72 bookings'), findsOneWidget);
  });

  testWidgets('when nothing is affected the notice says that, held or not, and an older server says nothing', (tester) async {
    await _open(tester, _Leases(after: const LeaseAfter()));
    await _giveNotice(tester);
    expect(find.text('Saved. No class and no booking is affected.'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _open(tester, _Leases(after: const LeaseAfter(), held: true));
    await _giveNotice(tester);
    expect(find.textContaining('No class and no booking would be affected.'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _open(tester, _Leases());
    await _giveNotice(tester);
    expect(_key('lease-after'), findsNothing);
    expect(find.textContaining('No class and no booking'), findsNothing);
  });

  testWidgets('a running lease saved with a place less shows what stands there', (tester) async {
    await _open(tester, _Leases(after: _ending));
    await _tap(tester, _key('lease-edit-demo-lease-premises'));
    await _tap(tester, _key('lease-save'));
    expect(_key('lease-after'), findsOneWidget);
  });
}
