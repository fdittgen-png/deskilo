// SPDX-License-Identifier: AGPL-3.0-or-later
//
// From "To do" to the list of what the runs could not issue, through the real app: a missing address or missing business
// details are entered on their own page, which stands in front of the list; back in the list the row offers "Issue", and
// issuing makes it go. The question before it can be left, a refusal is said in the list, and one tap issues once.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/seed/demo_newcomers_seed.dart';
import 'package:deskilo/features/money/domain/billing_rules.dart';
import 'package:deskilo/features/money/presentation/invoicing/not_issued_list.dart';
import 'package:deskilo/features/money/presentation/screens/legal_identity_screen.dart';
import 'package:deskilo/features/money/providers/billing_run_overview_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';
import '../../helpers/screens/demo_journeys.dart' show pumpDemo;
import '../../helpers/screens/invoices.dart';

final _en = AppLocalizationsEn();

/// A subscription of [member] in [period] that the run could not issue for [reason].
NotIssued _row(String member, String name, String period, NotIssuedReason reason, {List<String> detail = const []}) =>
    NotIssued(
      memberId: member,
      name: name,
      kind: NotIssuedKind.subscription,
      subjectId: member,
      period: period,
      reason: reason,
      detail: detail,
    );

/// The Demo keeps drawing, so a settle would not end: enough frames for its reads and transitions.
Future<void> _pumps(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Taps [key], which must be in front: a control behind another page does not count.
Future<void> _tap(WidgetTester tester, String key) async {
  final control = find.byKey(ValueKey(key));
  await tester.ensureVisible(control.first);
  await _pumps(tester);
  expect(control.hitTestable(), findsOneWidget, reason: '$key is in front');
  await tester.tap(control.hitTestable());
  await _pumps(tester);
}

/// Opens the list from "To do" of the invoicing page.
Future<void> _openList(WidgetTester tester) async {
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/invoices');
  await _pumps(tester);
  await openInvoicingTodo(tester);
  await _tap(tester, 'invoicing-todo-notIssued');
  expect(find.byType(NotIssuedList), findsOneWidget);
}

/// The words on the button of [row].
String _button(WidgetTester tester, NotIssued row) => tester
    .widget<Text>(find.descendant(of: find.byKey(ValueKey('not-issued-step-${row.id}')), matching: find.byType(Text)))
    .data!;

/// The money store whose issue waits for [gate] and then answers [refusal] when one is set.
class _Money extends DemoMoney {
  Completer<void>? gate;
  PostgrestException? refusal;
  int asked = 0;

  @override
  DemoInvoiceCommands get invoiceCommands => _commands;
  late final _commands = _Commands(this);
}

/// Counts what is asked for, and holds or refuses it as its store says.
class _Commands extends DemoInvoiceCommands {
  _Commands(this._o) : super(_o);
  final _Money _o;

  @override
  Future<String> createInvoice({
    required String workspaceId,
    required String memberId,
    required String period,
    String? replacesId,
    bool detailed = false,
    InvoiceKind kind = InvoiceKind.full,
    String buyerReference = '',
    String purchaseOrder = '',
    String correctionReason = '',
  }) async {
    _o.asked++;
    await _o.gate?.future;
    if (_o.refusal case final refusal?) throw refusal;
    return super.createInvoice(workspaceId: workspaceId, memberId: memberId, period: period, kind: kind);
  }
}

void main() {
  for (final (name, size) in [('at the desk', const Size(1440, 1000)), ('on a phone', const Size(390, 844))]) {
    testWidgets("$name: the customer's page is in front, back returns to the list, and issuing ends the row", (
      tester,
    ) async {
      final f = (await pumpDemo(tester, openHub: false, size: size)).fixture;
      final row = (await f.money.billing.fetchRunOverview('ws-1')).notIssued.single;
      expect((row.memberId, row.period, row.reason), (demoStudioNord, '2026-05', NotIssuedReason.customerDetailsMissing));
      await _openList(tester);
      expect(_button(tester, row), _en.notIssuedCustomer);
      await _tap(tester, 'not-issued-step-${row.id}');
      if (find.byKey(const ValueKey('member-section-manage')).evaluate().isNotEmpty) {
        await _tap(tester, 'member-section-manage');
      }
      await _tap(tester, 'member-page-managed-edit');
      await tester.enterText(find.byKey(const ValueKey('personal-info-street')), '14 quai du Nord');
      await tester.enterText(find.byKey(const ValueKey('personal-info-postal-code')), '34120');
      await tester.enterText(find.byKey(const ValueKey('personal-info-city')), 'Pézenas');
      await _tap(tester, 'personal-info-save');
      await tester.pageBack();
      await _pumps(tester);

      expect(find.byKey(ValueKey('not-issued-step-${row.id}')).hitTestable(), findsOneWidget, reason: 'back in the list');
      expect(_button(tester, row), _en.notIssuedIssue, reason: 'nothing is missing any more');
      await _tap(tester, 'not-issued-step-${row.id}');
      await _tap(tester, 'not-issued-confirm');
      final issued = f.money.invoices.singleWhere((i) => i.memberId == demoStudioNord);
      expect((issued.period, issued.kind), ('2026-05', InvoiceKind.subscription));
      expect(issued.memberAddress, contains('14 quai du Nord'));
      expect(find.byKey(ValueKey('not-issued-${row.id}')), findsNothing);
      expect(find.text(_en.notIssuedEmpty), findsOneWidget);
    });
  }

  testWidgets("the page of the business's details is in front, and back in the list the row can be issued", (tester) async {
    final f = (await pumpDemo(tester, openHub: false, size: const Size(1440, 1000))).fixture;
    final row = _row('member-2', 'Bruno Kessler', '2026-05', NotIssuedReason.businessDetailsMissing, detail: ['seller_address']);
    f.money
      ..runOverview = BillingRunOverview(notIssued: [row])
      ..invoiceMissing = const ['seller_address'];
    // the Demo has read its own list on the way in
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).invalidate(billingRunOverviewProvider);
    await _openList(tester);
    expect(_button(tester, row), _en.notIssuedBusiness);
    await _tap(tester, 'not-issued-step-${row.id}');
    expect(find.byKey(ValueKey('not-issued-step-${row.id}')).hitTestable(), findsNothing, reason: 'the page is in front');
    expect(find.byType(LegalIdentityScreen).hitTestable(), findsOneWidget);
    f.money.invoiceMissing = const [];
    await tester.pageBack();
    await _pumps(tester);
    expect(_button(tester, row), _en.notIssuedIssue);
    await _tap(tester, 'not-issued-step-${row.id}');
    await _tap(tester, 'not-issued-confirm');
    expect(find.byKey(ValueKey('not-issued-${row.id}')), findsNothing);
  });

  group('issuing from a row', () {
    final row = _row('member-1', 'Flo', '2026-01', NotIssuedReason.serverFault, detail: ['fault']);
    final step = find.byKey(ValueKey('not-issued-step-${row.id}'));

    /// The app over [money], its list open at [row].
    Future<void> open(WidgetTester tester, _Money money) async {
      money.runOverview = BillingRunOverview(notIssued: [row]);
      await pumpInvoices(tester, money: money);
      await _openList(tester);
    }

    testWidgets('left at the question, nothing is issued; confirmed, it is issued and said', (tester) async {
      final money = _Money();
      await open(tester, money);
      await _tap(tester, 'not-issued-step-${row.id}');
      expect(find.descendant(of: find.byType(NotIssuedConfirm), matching: find.textContaining('Flo, January')), findsOneWidget);
      await _tap(tester, 'not-issued-cancel');
      expect(money.asked, 0);
      expect(step.hitTestable(), findsOneWidget);
      await _tap(tester, 'not-issued-step-${row.id}');
      await tester.tap(find.byKey(const ValueKey('not-issued-confirm')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.descendant(of: find.byType(NotIssuedList), matching: find.text(_en.invoiceIssued)), findsOneWidget);
      expect(money.asked, 1);
      expect(money.invoices.single.kind, InvoiceKind.subscription);
      expect(step, findsNothing);
      await _pumps(tester);
    });

    testWidgets('a refusal of the server is said in the list, and the row stays to try again', (tester) async {
      final money = _Money()..refusal = const PostgrestException(message: 'missing', code: DkCode.dki01);
      await open(tester, money);
      await _tap(tester, 'not-issued-step-${row.id}');
      await tester.tap(find.byKey(const ValueKey('not-issued-confirm')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.descendant(of: find.byType(NotIssuedList), matching: find.text(_en.invoiceEssentialsRefused)),
        findsOneWidget,
      );
      await _pumps(tester);
      expect(money.invoices, isEmpty);
      money.refusal = null;
      await _tap(tester, 'not-issued-step-${row.id}');
      await _tap(tester, 'not-issued-confirm');
      expect(money.invoices, hasLength(1));
      expect(step, findsNothing);
    });

    testWidgets('a second tap while it runs asks for nothing', (tester) async {
      final money = _Money()..gate = Completer<void>();
      await open(tester, money);
      await _tap(tester, 'not-issued-step-${row.id}');
      await _tap(tester, 'not-issued-confirm');
      expect(tester.widget<FilledButton>(step).onPressed, isNull);
      await tester.tap(step, warnIfMissed: false);
      await _pumps(tester);
      expect(find.byKey(const ValueKey('not-issued-confirm')), findsNothing);
      expect(money.asked, 1);
      money.gate!.complete();
      await _pumps(tester);
      expect(money.invoices, hasLength(1));
      expect(step, findsNothing);
    });
  });
}
