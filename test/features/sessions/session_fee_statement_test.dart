// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a studio does with its freelance teachers' fees, on a phone (390) and at a desk (1440), at text scale 1 and 2: the fee
// beside the engagement, the suppliers of a month, a statement made, corrected and confirmed, the supplier's invoice linked
// with its difference, and what is said when the statement moved on or an answer was lost.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/sessions/application/session_fee_commands.dart';
import 'package:deskilo/features/sessions/domain/session_engagement_choice.dart';
import 'package:deskilo/features/sessions/domain/session_fee_changes.dart';
import 'package:deskilo/features/sessions/presentation/session_fee_line_sheets.dart';
import 'package:deskilo/features/sessions/presentation/session_fee_questions.dart';
import 'package:deskilo/features/sessions/presentation/session_fee_rule_sheet.dart';
import 'package:deskilo/features/sessions/providers/session_fee_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

/// The month the statements of these tests are for: the one before the tests' day.
final _month = DateTime(kTestNow.year, kTestNow.month - 1);
final _today = DateTime(kTestNow.year, kTestNow.month, kTestNow.day);

DateTime _on(int day, [int hour = 18]) => DateTime(_month.year, _month.month, day, hour);

const _emil = 'e-emil';

/// The fees of two suppliers: Emil comes as a contractor, Rosa and Tom are sent by a studio.
class _Desk {
  _Desk({
    this.makes = true,
    this.sessions = const [],
    Map<String, ({String supplierId, SessionFeeBill bill})> bills = const {},
    List<SessionFeeRule>? rules,
  }) : bills = InMemoryFeeBills(bills: bills) {
    fees = _Fees(
      FeeBooks(
        currency: 'EUR',
        today: () => today,
        sessions: () => sessions,
        engagements: () => engagements,
        suppliers: () => const [
          FeeSupplier(id: 'sup-emil', name: 'Emil Brandt Pilates'),
          FeeSupplier(id: 'sup-flow', name: 'Flow Collective'),
        ],
        practitionerNames: const {'p-emil': 'Emil Brandt', 'p-rosa': 'Rosa Lind', 'p-tom': 'Tom Vidal'},
        serviceNames: const {'s-mat': 'Mat Pilates'},
        bills: this.bills,
        generates: () => makes,
      ),
      rules: rules ?? [_rule()],
    );
  }

  final bool makes;
  DateTime today = _today;
  List<GivenSession> sessions;
  final InMemoryFeeBills bills;
  late final _Fees fees;

  final List<PractitionerEngagement> engagements = [
    for (final (id, who, kind, supplier) in const [
      (_emil, 'p-emil', EngagementKind.contractor, 'sup-emil'),
      ('e-rosa', 'p-rosa', EngagementKind.supplied, 'sup-flow'),
      ('e-tom', 'p-tom', EngagementKind.supplied, 'sup-flow'),
    ])
      PractitionerEngagement(
        id: id,
        practitionerId: who,
        kind: kind,
        validFrom: DateTime(2025),
        supplierId: supplier,
        supplierName: supplier == 'sup-emil' ? 'Emil Brandt Pilates' : 'Flow Collective',
      ),
  ];

  /// The bills as the purchases page reads them.
  List<PurchaseSummary> purchases = const [];

  SessionFeeStatement get statement => fees.held.statements.firstWhere((s) => s.supplierId == 'sup-emil');
}

/// 40.00 a session for Emil, from the year's start.
SessionFeeRule _rule({String engagement = _emil, String who = 'p-emil'}) => SessionFeeRule(
  id: 'r-$engagement',
  engagementId: engagement,
  practitionerId: who,
  basis: FeeBasis.session,
  amountMinor: 4000,
  currency: 'EUR',
  validFrom: DateTime(2025),
);

GivenSession _session(
  String id,
  int day, {
  String? engagement = _emil,
  String who = 'p-emil',
  GivenSessionState state = GivenSessionState.completed,
}) => GivenSession(
  id: id,
  practitionerId: who,
  engagementId: engagement,
  serviceId: 's-mat',
  startsAt: _on(day),
  minutes: 60,
  state: state,
  booked: 8,
  attended: 6,
);

/// Two sessions given and one called off.
List<GivenSession> get _threeSessions => [
  _session('a', 3),
  _session('b', 10),
  _session('c', 17, state: GivenSessionState.calledOff),
];

/// The in-memory port, which keeps the last read for the tests, loses the next answer when told to, and fails a read.
class _Fees extends InMemorySessionFees {
  _Fees(super.books, {super.rules});

  FeeStatementsRead held = const FeeStatementsRead(statements: [], suppliers: []);
  bool loseNext = false;
  bool failReads = false;
  final List<String> requests = [];

  @override
  Future<FeeStatementsRead> statements(String workspaceId, {DateTime? day, String? supplierId}) async {
    if (failReads) throw StateError('the read failed');
    return held = await super.statements(workspaceId, day: day, supplierId: supplierId);
  }

  @override
  Future<FeeAnswer> changeLine(
    String workspaceId, {
    required String statementId,
    required int revision,
    required FeeLineChange change,
    required String requestId,
  }) async {
    requests.add(requestId);
    final answer = await super.changeLine(
      workspaceId,
      statementId: statementId,
      revision: revision,
      change: change,
      requestId: requestId,
    );
    if (loseNext) {
      loseNext = false;
      throw TimeoutException('no answer');
    }
    return answer;
  }
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// The widget [key] with [text] in it.
Finder _says(String key, String text) =>
    find.descendant(of: _key(key), matching: find.textContaining(text), matchRoot: true);

Future<void> _tap(WidgetTester tester, String key) => _tapOn(tester, _key(key));

Future<void> _tapOn(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(find.descendant(of: _key(key), matching: find.byType(EditableText)), text);
  await tester.pumpAndSettle();
}

/// Waits until what [opening] opens is there; it is answered once it is left.
Future<void> _opened(WidgetTester tester, Future<Object?> opening) async {
  unawaited(opening);
  await tester.pumpAndSettle();
}

/// Reads the statement again, as a page opened anew does.
Future<void> _reread(WidgetTester tester) async {
  ProviderScope.containerOf(tester.element(_key('fee-total'))).invalidate(supplierFeesProvider);
  await tester.pumpAndSettle();
}

GoRouter _router(WidgetTester tester) => GoRouter.of(tester.element(find.byType(Scaffold).first));

typedef _Look = ({Size size, double scale});

const Map<String, _Look> _looks = {
  'phone': (size: Size(390, 844), scale: 1),
  'phone, large text': (size: Size(390, 844), scale: 2),
  'desk': (size: Size(1440, 960), scale: 1),
  'desk, large text': (size: Size(1440, 960), scale: 2),
};

/// Opens the app on [to], with [desk]'s fees.
Future<void> _pump(
  WidgetTester tester,
  _Look look,
  _Desk desk, {
  String to = '/money/fee-statements',
  bool feature = true,
  Set<WorkspacePermission>? held,
}) async {
  tester.view.physicalSize = look.size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = look.scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          sessionEngagements: _Naming(desk),
          sessionResources: InMemorySessionResources(
            offered: (_, _) async => false,
            practitioners: const {
              'ws-1': [
                SessionPractitioner(id: 'p-emil', displayName: 'Emil Brandt'),
                SessionPractitioner(id: 'p-dalia', displayName: 'Dalia Okafor'),
              ],
            },
            engagements: InMemoryPractitionerEngagements(
              engagements: {
                'ws-1': [
                  ...desk.engagements,
                  PractitionerEngagement(
                    id: 'e-dalia',
                    practitionerId: 'p-dalia',
                    kind: EngagementKind.employee,
                    validFrom: DateTime(2025),
                    memberId: 'member-2',
                  ),
                ],
              },
            ),
          ),
        ),
        sessionFeePortProvider.overrideWithValue(desk.fees),
        feeMakesBillProvider.overrideWith((ref, _) async => desk.makes),
        purchasesProvider.overrideWith((ref, _) async => desk.purchases),
        if (held != null) myPermissionsProvider.overrideWithValue(held),
        enabledFeaturesSyncProvider.overrideWithValue({
          for (final f in WorkspaceFeature.values)
            if (feature || f != WorkspaceFeature.sessionFreelanceFees) f,
        }),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(_router(tester).push(to));
  await tester.pumpAndSettle();
}

/// Names the engagement of a session of [desk], as the server does.
class _Naming implements SessionEngagementPort {
  _Naming(this.desk);

  final _Desk desk;

  @override
  Future<List<SessionEngagementWaiting>> waiting(String workspaceId) async => const [];

  @override
  Future<void> choose(
    String workspaceId,
    String sessionId,
    String engagementId, {
    required int expectedRevision,
  }) async {
    desk.sessions = [_session(sessionId, 3, engagement: engagementId)];
  }
}

const _emilPage = '/money/fee-statements/sup-emil';

/// Opens Emil's page and makes the statement of the month.
Future<void> _made(WidgetTester tester, _Look look, _Desk desk) async {
  await _pump(tester, look, desk, to: _emilPage);
  await _tap(tester, 'fee-propose');
}

/// A bill of 75.00 captured for Emil, in no statement yet.
({String supplierId, SessionFeeBill bill}) get _captured => (
  supplierId: 'sup-emil',
  bill: SessionFeeBill(
    purchaseId: 'inv-1',
    state: 'approved',
    currency: 'EUR',
    grossMinor: 7500,
    reference: 'EB-17',
    date: _today,
  ),
);

final _capturedPurchase = PurchaseSummary(
  id: 'inv-1',
  kind: PurchaseKind.bill,
  state: PurchaseState.approved,
  category: '',
  reference: 'EB-17',
  currency: 'EUR',
  grossCents: 7500,
  originalDate: _today,
  supplierId: 'sup-emil',
);

void main() {
  group('the commands', () {
    test('a line whose answer was lost is written once when it is sent again', () async {
      final desk = _Desk(sessions: _threeSessions);
      var n = 0;
      final commands = SessionFeeCommands(desk.fees, newId: () => 'req-${n++}', isLost: (e) => e is TimeoutException);
      await commands.propose('ws-1', supplierId: 'sup-emil', month: _month);
      final read = (await desk.fees.statements('ws-1', supplierId: 'sup-emil')).statements.single;
      const change = AdjustmentChange(label: 'Travel', amountMinor: 500);
      desk.fees.loseNext = true;
      expect(await commands.changeLine('ws-1', read, change), isA<FeeLost<FeeAnswer>>());
      final moved = (await desk.fees.statements('ws-1', supplierId: 'sup-emil')).statements.single;
      expect(await commands.changeLine('ws-1', moved, change), isA<FeeDone<FeeAnswer>>());
      expect(desk.fees.requests.toSet(), hasLength(1));
      final after = (await desk.fees.statements('ws-1', supplierId: 'sup-emil')).statements.single;
      expect(after.lines.where((l) => l.kind == FeeLineKind.adjustment), hasLength(1));
      expect(after.totalMinor, 8500);
    });

    test('an older read is answered as moved, and the changes say what came', () async {
      final desk = _Desk(sessions: _threeSessions);
      final commands = SessionFeeCommands(desk.fees);
      await commands.propose('ws-1', supplierId: 'sup-emil', month: _month);
      final read = (await desk.fees.statements('ws-1', supplierId: 'sup-emil')).statements.single;
      await commands.changeLine('ws-1', read, const AdjustmentChange(label: 'Travel', amountMinor: 500));
      expect(
        await commands.changeLine('ws-1', read, const AdjustmentChange(label: 'Mats', amountMinor: 300)),
        isA<FeeMoved<FeeAnswer>>(),
      );
      final now = (await desk.fees.statements('ws-1', supplierId: 'sup-emil')).statements.single;
      final changes = FeeStatementChanges.between(read, now);
      expect((changes.beforeMinor, changes.afterMinor), (8000, 8500));
      expect(changes.added.single.label, 'Travel');
      expect(changes.gone, isEmpty);
      expect(changes.changed, isEmpty);
    });

    test('a fee that paid is ended, never changed or taken back', () async {
      final desk = _Desk(sessions: _threeSessions);
      final commands = SessionFeeCommands(desk.fees);
      await commands.propose('ws-1', supplierId: 'sup-emil', month: _month);
      final s = (await desk.fees.statements('ws-1', supplierId: 'sup-emil')).statements.single;
      expect(await commands.confirm('ws-1', s), isA<FeeDone<FeeAnswer>>());
      final used = (await desk.fees.rules('ws-1', practitionerId: 'p-emil')).single;
      expect(used.usedUntil, isNotNull);
      expect(await commands.removeRule('ws-1', used.id), isA<FeeRefused<void>>());
      final ended = await commands.saveRule('ws-1', used.endingOn(DateTime(_today.year, _today.month + 1)));
      expect(ended, isA<FeeDone<SessionFeeRule>>());
    });
  });

  for (final MapEntry(key: name, value: look) in _looks.entries) {
    testWidgets('the month lists the suppliers, and a statement is made from it ($name)', (tester) async {
      final desk = _Desk(sessions: _threeSessions);
      await _pump(tester, look, desk);
      expect(find.text('Emil Brandt Pilates'), findsOneWidget);
      expect(find.text('Flow Collective'), findsOneWidget);
      await _tapOn(tester, find.text('Emil Brandt Pilates'));
      expect(_key('fee-none-yet'), findsOneWidget);
      await _tap(tester, 'fee-propose');
      expect(_says('fee-total', '80.00'), findsOneWidget);
      expect(find.descendant(of: _key('fee-lines-p-emil'), matching: find.text('Emil Brandt')), findsOneWidget);
      expect(find.textContaining('Called off'), findsOneWidget);
      expect(find.textContaining('6 people came'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('confirming says that a bill is made and what stays open, then makes it ($name)', (tester) async {
      final desk = _Desk(
        sessions: [
          ..._threeSessions,
          _session('d', 24, state: GivenSessionState.notClosed),
        ],
      );
      await _made(tester, look, desk);
      expect(_key('fee-settle-d-roster'), findsOneWidget);
      await _tap(tester, 'fee-confirm');
      expect(_key('fee-confirm-question'), findsOneWidget);
      expect(_says('fee-confirm-owed', '80.00'), findsOneWidget);
      expect(_key('fee-confirm-open'), findsOneWidget);
      expect(_key('fee-confirm-unlinked'), findsNothing);
      expect(tester.takeException(), isNull);
      await _tap(tester, 'fee-confirm-yes');
      expect(desk.statement.confirmed, isTrue);
      expect(desk.statement.generated, isTrue);
      expect(_key('fee-confirm'), findsNothing);
      expect(_key('fee-adjust'), findsNothing);
      expect(find.text('Open the bill'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a bill in no statement is offered first, and its difference is asked for ($name)', (tester) async {
      final desk = _Desk(sessions: _threeSessions, bills: {'inv-1': _captured})..purchases = [_capturedPurchase];
      await _made(tester, look, desk);
      expect(_key('fee-unlinked'), findsOneWidget);
      await _tap(tester, 'fee-confirm');
      expect(_key('fee-confirm-unlinked'), findsOneWidget);
      await _tap(tester, 'fee-confirm-link');
      await _tap(tester, 'fee-invoice-inv-1');
      expect(_key('fee-difference'), findsOneWidget);
      expect(_says('fee-difference-statement', '80.00'), findsOneWidget);
      expect(_says('fee-difference-invoice', '75.00'), findsOneWidget);
      expect(_says('fee-difference-amount', '5.00'), findsOneWidget);
      await _tap(tester, 'fee-difference-back');
      expect(desk.statement.document, isNull);
      await _tap(tester, 'fee-link');
      await _tap(tester, 'fee-invoice-inv-1');
      await _tap(tester, 'fee-difference-accept');
      expect(desk.statement.document?.purchaseId, 'inv-1');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a statement that moved is read again, says what changed, and keeps what was typed ($name)', (
      tester,
    ) async {
      final desk = _Desk(sessions: _threeSessions);
      await _made(tester, look, desk);
      await _tap(tester, 'fee-adjust');
      await _type(tester, 'fee-adjust-label', 'Travel');
      await _type(tester, 'fee-adjust-amount', '-5');
      // somebody else writes a line meanwhile
      await SessionFeeCommands(desk.fees)
          .changeLine('ws-1', desk.statement, const AdjustmentChange(label: 'Mats', amountMinor: 300));
      await _tap(tester, 'fee-adjust-save');
      expect(find.text('Travel'), findsOneWidget);
      expect(find.textContaining('83.00'), findsWidgets);
      await _tap(tester, 'fee-adjust-save');
      expect(_key('fee-adjust-save'), findsNothing);
      expect(_says('fee-total', '78.00'), findsOneWidget);
      final lines = desk.statement.lines.where((l) => l.kind == FeeLineKind.adjustment);
      expect(lines.map((l) => l.label), unorderedEquals(['Mats', 'Travel']));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the fee of an engagement is set, changed and taken back beside it ($name)', (tester) async {
      final desk = _Desk(rules: []);
      await _pump(tester, look, desk, to: '/sessions/practitioners');
      await _tap(tester, 'session-practitioner-open-p-emil');
      expect(_key('fee-rules-none-$_emil'), findsOneWidget);
      await _tap(tester, 'fee-rule-add-$_emil');
      await _tap(tester, 'fee-rule-save');
      expect(_key('fee-rule-save'), findsOneWidget, reason: 'a fee without an amount is not saved');
      await _type(tester, 'fee-rule-amount', '45');
      await _tap(tester, 'fee-rule-basis-hour');
      await _tap(tester, 'fee-rule-save');
      var rule = (await desk.fees.rules('ws-1', practitionerId: 'p-emil')).single;
      expect((rule.amountMinor, rule.basis), (4500, FeeBasis.hour));
      expect(find.textContaining('45.00'), findsOneWidget);
      await _tap(tester, 'fee-rule-open-${rule.id}');
      await _type(tester, 'fee-rule-amount', '50');
      await _tap(tester, 'fee-rule-save');
      rule = (await desk.fees.rules('ws-1', practitionerId: 'p-emil')).single;
      expect(rule.amountMinor, 5000);
      await _tap(tester, 'fee-rule-remove-${rule.id}');
      expect(await desk.fees.rules('ws-1', practitionerId: 'p-emil'), isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  const phone = (size: Size(390, 844), scale: 1.0);

  for (final MapEntry(key: name, value: look) in _looks.entries) {
    testWidgets('each question and sheet stands alone: nothing is cut off ($name)', (tester) async {
      await _pump(tester, look, _Desk());
      final context = tester.element(find.byType(Scaffold).last);
      final statement = SessionFeeStatement(
        id: 'f-1',
        supplierId: 'sup-emil',
        supplierName: 'Emil Brandt Pilates',
        periodStart: _month,
        periodEnd: DateTime(_month.year, _month.month + 1),
        currency: 'EUR',
        confirmed: false,
        revision: 1,
        lines: const [],
        totalMinor: 8000,
      );
      final line = SessionFeeLine(
        id: 'l-1',
        kind: FeeLineKind.session,
        feeMinor: 4000,
        day: _on(3),
        serviceName: 'Mat Pilates',
      );
      Future<String?> refused(FeeLineChange change) async => 'refused';

      // the bills could not be read: the question says so and offers none to link
      await _opened(tester, showFeeConfirmQuestion(context, statement: statement, makesBill: true, unlinked: null));
      expect(_key('fee-confirm-unlinked'), findsOneWidget);
      expect(_key('fee-confirm-link'), findsNothing);
      await _tap(tester, 'fee-confirm-cancel');

      await _opened(tester, showFeeInvoiceChoice(context, const []));
      expect(_key('fee-invoice-none'), findsOneWidget);
      await _tap(tester, 'fee-invoice-cancel');

      final difference = showFeeDifferenceQuestion(
        context,
        FeeDifference(statementMinor: 8000, invoice: _captured.bill, differenceMinor: -500),
      );
      await _opened(tester, difference);
      await _tap(tester, 'fee-difference-back');
      expect(await difference, isFalse);

      final target = FeeRuleTarget(
        workspaceId: 'ws-1',
        engagementId: _emil,
        practitionerId: 'p-emil',
        currency: 'EUR',
        from: _month,
        services: const [('s-mat', 'Mat Pilates')],
      );
      await _opened(tester, showSessionFeeRuleSheet(context, target));
      expect(_key('fee-rule-service'), findsOneWidget);
      await _tap(tester, 'form-sheet-cancel');

      // left without a session and an amount, nothing is written
      unawaited(showFeeCorrectionSheet(context, currency: 'EUR', confirmed: [line], write: refused, moved: () => null));
      await tester.pumpAndSettle();
      await _tap(tester, 'fee-correct-save');
      expect(find.text('refused'), findsNothing);
      expect(_key('fee-correct-session'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('with the invoice awaited, confirming makes no bill, and the invoice is linked later', (tester) async {
    final desk = _Desk(makes: false, sessions: _threeSessions);
    await _made(tester, phone, desk);
    await _tap(tester, 'fee-confirm');
    expect(_says('fee-confirm-owed', 'No bill is made'), findsOneWidget);
    await _tap(tester, 'fee-confirm-yes');
    expect(desk.statement.confirmed, isTrue);
    expect(desk.statement.document, isNull);
    expect(_key('fee-link'), findsOneWidget);
  });

  testWidgets('an invoice edited after it was linked shows its difference again', (tester) async {
    final desk = _Desk(sessions: _threeSessions, bills: {'inv-1': _captured})..purchases = [_capturedPurchase];
    await _made(tester, phone, desk);
    await _tap(tester, 'fee-link');
    await _tap(tester, 'fee-invoice-inv-1');
    await _tap(tester, 'fee-difference-accept');
    await _tap(tester, 'fee-confirm');
    if (_key('fee-confirm-yes').evaluate().isNotEmpty) {
      await _tap(tester, 'fee-confirm-yes');
    }
    if (_key('fee-difference-accept').evaluate().isNotEmpty) {
      await _tap(tester, 'fee-difference-accept');
    }
    expect(desk.statement.confirmed, isTrue);
    expect(_key('fee-difference-accepted'), findsOneWidget);
    desk.bills.change('inv-1', grossMinor: 9000);
    await _reread(tester);
    expect(_key('fee-difference-open'), findsOneWidget);
    // and what to do about it
    expect(find.textContaining('bring the difference onto the next statement as an adjustment'), findsOneWidget);
  });

  testWidgets('a rejected bill is made again', (tester) async {
    final desk = _Desk(sessions: _threeSessions);
    await _made(tester, phone, desk);
    await _tap(tester, 'fee-confirm');
    await _tap(tester, 'fee-confirm-yes');
    final first = desk.statement.document!.purchaseId;
    desk.bills.change(first, state: 'rejected');
    await _reread(tester);
    expect(find.text('Make the bill again'), findsOneWidget);
    await _tap(tester, 'fee-bill-again');
    expect(desk.statement.document!.purchaseId, isNot(first));
    expect(_key('fee-bill-again'), findsNothing);
  });

  testWidgets('a session without a fee gets one from the statement, which then holds it', (tester) async {
    final desk = _Desk(sessions: _threeSessions, rules: []);
    await _made(tester, phone, desk);
    expect(_key('fee-settle-a-rule'), findsOneWidget);
    await _tap(tester, 'fee-settle-a-rule');
    await _type(tester, 'fee-rule-amount', '40');
    await _tap(tester, 'fee-rule-save');
    expect(_key('fee-settle'), findsNothing);
    expect(desk.statement.totalMinor, 8000);
  });

  testWidgets('a session of no engagement is named from the statement, which then holds it', (tester) async {
    final desk = _Desk(sessions: [_session('a', 3, engagement: null)]);
    await _made(tester, phone, desk);
    await _tap(tester, 'fee-settle-a-as-$_emil');
    expect(_key('fee-settle'), findsNothing);
    expect(desk.statement.totalMinor, 4000);
  });

  testWidgets('whoever keeps no services is told who settles a session', (tester) async {
    final desk = _Desk(sessions: [_session('a', 3, engagement: null)]);
    await _pump(
      tester,
      phone,
      desk,
      to: _emilPage,
      held: {...WorkspacePermission.values}..remove(WorkspacePermission.manageServices),
    );
    await _tap(tester, 'fee-propose');
    expect(_key('fee-settle-a-p-emil'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => '${w.key}'.contains('fee-settle-a-as-')), findsNothing);
  });

  testWidgets('a session confirmed before is corrected on the next statement', (tester) async {
    final desk = _Desk(sessions: _threeSessions);
    final commands = SessionFeeCommands(desk.fees);
    final before = DateTime(_month.year, _month.month - 1, 5, 18);
    desk.sessions = [
      GivenSession(
        id: 'old',
        practitionerId: 'p-emil',
        engagementId: _emil,
        serviceId: 's-mat',
        startsAt: before,
        minutes: 60,
        booked: 2,
        attended: 2,
      ),
      ..._threeSessions,
    ];
    await commands.propose('ws-1', supplierId: 'sup-emil', month: DateTime(before.year, before.month));
    final old = (await desk.fees.statements('ws-1', supplierId: 'sup-emil')).statements.single;
    await commands.confirm('ws-1', old);
    await _made(tester, phone, desk);
    await _tap(tester, 'fee-correct');
    await _tap(tester, 'fee-correct-session');
    await _tapOn(tester, _key('fee-correct-session-${old.lines.single.id}').last);
    await _type(tester, 'fee-correct-amount', '55');
    await _type(tester, 'fee-correct-label', 'The longer class');
    await _tap(tester, 'fee-correct-save');
    expect(_says('fee-total', '95.00'), findsOneWidget);
  });

  testWidgets('the month that runs is not confirmed yet', (tester) async {
    final desk = _Desk(sessions: _threeSessions)..today = _today;
    final running = '${_today.year}-${'${_today.month}'.padLeft(2, '0')}-01';
    await _pump(tester, phone, desk, to: '$_emilPage?month=$running');
    await _tap(tester, 'fee-propose');
    expect(_key('fee-running'), findsOneWidget);
    expect(tester.widget<FilledButton>(_key('fee-confirm')).onPressed, isNull);
  });

  testWidgets('a read that fails says so and is tried again', (tester) async {
    final desk = _Desk(sessions: _threeSessions)..fees.failReads = true;
    await _pump(tester, phone, desk, to: _emilPage);
    expect(_key('fee-none-yet'), findsNothing);
    expect(find.textContaining('the read failed'), findsNothing);
    desk.fees.failReads = false;
    expect(_key('read-failure'), findsOneWidget);
    await _tap(tester, 'inline-banner-action');
    expect(_key('fee-none-yet'), findsOneWidget);
  });

  testWidgets('a fee that paid offers its end only', (tester) async {
    final desk = _Desk(sessions: _threeSessions);
    final commands = SessionFeeCommands(desk.fees);
    await commands.propose('ws-1', supplierId: 'sup-emil', month: _month);
    await desk.fees.statements('ws-1', supplierId: 'sup-emil');
    await commands.confirm('ws-1', desk.statement);
    await _pump(tester, phone, desk, to: '/sessions/practitioners');
    await _tap(tester, 'session-practitioner-open-p-emil');
    expect(_key('fee-rule-remove-r-$_emil'), findsNothing);
    await _tap(tester, 'fee-rule-open-r-$_emil');
    expect(_key('fee-rule-used'), findsOneWidget);
    expect(_key('fee-rule-amount'), findsNothing);
    expect(_key('fee-rule-until'), findsOneWidget);
  });

  testWidgets('an employee has no fee, and nobody sees one without the feature or both rights', (tester) async {
    await _pump(tester, phone, _Desk(), to: '/sessions/practitioners');
    await _tap(tester, 'session-practitioner-open-p-dalia');
    expect(_key('practitioner-fees-e-dalia'), findsNothing);
  });

  for (final (why, feature, held) in [
    ('the feature is off', false, null),
    ('the finances are not theirs', true, {...WorkspacePermission.values}..remove(WorkspacePermission.viewFinances)),
  ]) {
    testWidgets('no fee and no page while $why', (tester) async {
      await _pump(tester, phone, _Desk(), to: '/sessions/practitioners', feature: feature, held: held);
      await _tap(tester, 'session-practitioner-open-p-emil');
      expect(_key('practitioner-fees-$_emil'), findsNothing);
      _router(tester).go('/money/fee-statements');
      await tester.pumpAndSettle();
      expect(_router(tester).state.uri.path, isNot('/money/fee-statements'));
    });
  }
}
