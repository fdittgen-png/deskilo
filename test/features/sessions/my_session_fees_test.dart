// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A freelance teacher reads their own fee statements, on a phone (390) and at a desk (1440), at text scale 1 and 2: the months,
// their lines and nothing of anybody else; who is offered the page, and what it says without a statement or without an answer.
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/me/domain/me_calendar.dart';
import 'package:deskilo/features/me/presentation/me_calendar_screen.dart';
import 'package:deskilo/features/me/providers/me_calendar_providers.dart';
import 'package:deskilo/features/sessions/domain/practitioner_engagements.dart';
import 'package:deskilo/features/sessions/presentation/my_session_fees_screen.dart';
import 'package:deskilo/features/sessions/providers/session_fee_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// A calendar with nothing in it.
class _Empty implements MeCalendarRepository {
  const _Empty();

  @override
  Future<MeCalendarPage> page(DateTime from, DateTime to, {MeCalendarCursor? after, int limit = 200}) async =>
      const MeCalendarPage([]);
}

/// The fees of a studio that sends two teachers on one statement; [mine] fails while [fails].
class _Fees extends InMemorySessionFees {
  _Fees(super.books) : super(rules: [for (final who in const ['emil', 'rosa']) _rule(who)]);

  bool fails = false;

  @override
  Future<List<MyFeeStatement>> mine(String workspaceId) async => fails ? throw StateError('unread') : super.mine(workspaceId);
}

SessionFeeRule _rule(String who) => SessionFeeRule(
  id: 'r-$who',
  engagementId: 'e-$who',
  practitionerId: 'p-$who',
  basis: FeeBasis.session,
  amountMinor: who == 'emil' ? 2500 : 7700,
  currency: 'EUR',
  validFrom: DateTime(2025),
);

/// The month that lies [back] months before the tests' day.
DateTime _month(int back) => DateTime(kTestNow.year, kTestNow.month - back);

/// Two confirmed months of Emil and Rosa, read by the practitioner [reader]; the month before last holds a session called off
/// and an adjustment.
Future<_Fees> _studio({String reader = 'p-emil', bool confirmed = true}) async {
  GivenSession given(String who, DateTime month, int day, {bool off = false}) => GivenSession(
    id: '$who-${month.month}-$day',
    practitionerId: 'p-$who',
    engagementId: 'e-$who',
    serviceId: 's-massage',
    startsAt: DateTime(month.year, month.month, day, 10),
    minutes: 60,
    state: off ? GivenSessionState.calledOff : GivenSessionState.completed,
    booked: 1,
    attended: off ? 0 : 1,
    lateCancelled: off ? 1 : 0,
  );
  final fees = _Fees(
    FeeBooks(
      currency: 'EUR',
      today: () => kTestNow,
      sessions: () => [
        given('emil', _month(2), 4),
        given('emil', _month(2), 5, off: true),
        given('emil', _month(1), 3),
        given('emil', _month(1), 6),
        given('rosa', _month(1), 7),
      ],
      engagements: () => [
        for (final who in const ['emil', 'rosa'])
          PractitionerEngagement(
            id: 'e-$who',
            practitionerId: 'p-$who',
            kind: EngagementKind.supplied,
            validFrom: DateTime(2025),
            supplierId: 'sup',
            supplierName: 'Flow Collective',
          ),
      ],
      suppliers: () => const [FeeSupplier(id: 'sup', name: 'Flow Collective')],
      practitionerNames: const {'p-emil': 'Emil Brandt', 'p-rosa': 'Rosa Lind'},
      serviceNames: const {'s-massage': 'Massage'},
      bills: InMemoryFeeBills(),
      myPractitionerIds: () => {reader},
    ),
  );
  for (final back in const [2, 1]) {
    var s = (await fees.propose('ws-1', supplierId: 'sup', day: _month(back), requestId: 'p$back')).statement;
    if (back == 2) {
      const change = AdjustmentChange(label: 'Travel', amountMinor: 1200, practitionerId: 'p-emil');
      s = (await fees.changeLine('ws-1', statementId: s.id, revision: s.revision, change: change, requestId: 'l')).statement;
    }
    if (confirmed) await fees.confirm('ws-1', statementId: s.id, revision: s.revision, requestId: 'c$back');
  }
  return fees;
}

/// Opens the calendar in Me for somebody who reads [fees] and holds [held].
Future<void> _pump(
  WidgetTester tester,
  _Fees fees, {
  Size size = const Size(390, 844),
  double scale = 1,
  Set<WorkspacePermission> held = const {},
  bool feature = true,
  String at = '/me/calendar',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  // a second studio in the same test starts from nothing read
  await tester.pumpWidget(const SizedBox.shrink());
  await pumpApp(
    tester,
    null,
    router: GoRouter(
      initialLocation: at,
      routes: [
        GoRoute(path: '/me/calendar', builder: (_, _) => MeCalendarScreen(openBusiness: (_, _, _) async {})),
        GoRoute(path: Routes.sessionMyFees, builder: (_, _) => const MySessionFeesScreen()),
      ],
    ),
    overrides: [
      ...standardTestOverrides(),
      meCalendarRepositoryProvider.overrideWithValue(const _Empty()),
      sessionFeePortProvider.overrideWithValue(fees),
      enabledFeaturesSyncProvider.overrideWithValue({
        for (final f in WorkspaceFeature.values)
          if (f != WorkspaceFeature.recordingPrivacy && (feature || f != WorkspaceFeature.sessionFreelanceFees)) f,
      }),
      myPermissionsProvider.overrideWithValue(held),
    ],
  );
  await tester.pumpAndSettle();
}

const _entry = ValueKey('me-calendar-my-fees');

/// Opens the three dots of the calendar, behind which a teacher's own pages stand.
Future<void> _more(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('me-calendar-more')));
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('me-calendar-download')), findsOneWidget, reason: 'the menu is open');
}

void main() {
  for (final (name, size, scale) in const [
    ('phone', Size(390, 844), 1.0),
    ('phone, large text', Size(390, 844), 2.0),
    ('desk', Size(1440, 960), 1.0),
    ('desk, large text', Size(1440, 960), 2.0),
  ]) {
    testWidgets('a teacher opens their months from their calendar and reads their own lines ($name)', (tester) async {
      await _pump(tester, await _studio(), size: size, scale: scale);
      await _more(tester);
      await tester.tap(find.byKey(_entry));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final months = find.byType(Card);
      expect(months, findsNWidgets(2));
      Finder within(int i, String text) => find.descendant(of: months.at(i), matching: find.textContaining(text));
      // the latest month first
      expect(within(0, '€50.00'), findsOneWidget);
      expect(within(0, 'Massage'), findsNWidgets(2));
      expect(within(0, '60 min'), findsNWidgets(2));
      expect(within(1, '€37.00'), findsOneWidget);
      expect(within(1, 'Called off'), findsOneWidget);
      expect(within(1, '€0.00'), findsOneWidget);
      expect(within(1, 'Travel'), findsOneWidget);
      // the other teacher of the supplier, her fee, the supplier and the sum of both are nobody's business here
      for (final others in ['Rosa', '€77.00', '€127.00', 'Flow Collective']) {
        expect(find.textContaining(others), findsNothing);
      }
    });
  }

  testWidgets('nobody is offered an empty page: no statement, not confirmed yet, or the feature off', (tester) async {
    await _pump(tester, await _studio(reader: 'p-other'), held: {WorkspacePermission.viewRoster});
    await _more(tester);
    expect(find.byKey(_entry), findsNothing);
    await _pump(tester, await _studio(confirmed: false), held: {WorkspacePermission.viewRoster});
    await _more(tester);
    expect(find.byKey(_entry), findsNothing);
    await _pump(tester, await _studio(), feature: false);
    await _more(tester);
    expect(find.byKey(_entry), findsNothing);
  });

  testWidgets('the page opened without a statement says so in one sentence', (tester) async {
    await _pump(tester, await _studio(reader: 'p-other'), at: Routes.sessionMyFees);
    expect(find.text('No statement of your fees has been confirmed yet.'), findsOneWidget);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('a read that failed is said to a teacher, and asked again', (tester) async {
    final fees = await _studio()
      ..fails = true;
    await _pump(tester, fees, held: {WorkspacePermission.bookOwnAppointments});
    await _more(tester);
    await tester.tap(find.byKey(_entry));
    await tester.pumpAndSettle();
    expect(find.textContaining('unread'), findsNothing);
    fees.fails = false;
    await tester.tap(find.byKey(const ValueKey('my-fees-retry')));
    await tester.pumpAndSettle();
    expect(find.textContaining('€50.00'), findsOneWidget);
  });

  testWidgets('a read that failed offers nothing to who does not teach', (tester) async {
    await _pump(tester, await _studio()
      ..fails = true);
    await _more(tester);
    expect(find.byKey(_entry), findsNothing);
  });
}
