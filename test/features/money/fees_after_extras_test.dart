// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A month whose extras are invoiced already still gets its fees: the billing assistant and the single invoice offer the
// part no invoice holds, for the amount that is then issued.
//
// Worked out by hand: a plan of 100 % costs 100.00, one of 50 % costs 50.00. Anna also has 74.70 of extras, invoiced by
// the night run. Left to invoice: 100.00 for Anna and 50.00 for Ben, 150.00 together and never 174.70.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/command_receipt.dart';
import 'package:deskilo/features/money/domain/month_unbilled.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_details_section.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_month_flow.dart';
import 'package:deskilo/features/money/presentation/report_facts_of.dart' show invoicePrintPeopleOf;
import 'package:deskilo/features/money/presentation/widgets/invoice_form_sheet.dart';
import 'package:deskilo/features/money/providers/closing_warnings_provider.dart';
import 'package:deskilo/features/money/providers/invoicing_overview_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _period = '2026-11';
const _fee = InvoiceLine(kind: 'subscription', label: '100', amountCents: 10000);
const _halfFee = InvoiceLine(kind: 'subscription', label: '50', amountCents: 5000);
const _extras = InvoiceLine(kind: 'service', label: 'Day pass', amountCents: 7470);
const _expense = InvoiceLine(kind: 'expense', label: 'Train ticket', amountCents: -8750);

/// A standing invoice of [member] for the month, of [kind].
Invoice _invoice(String member, InvoiceKind kind) => Invoice(
  id: 'i-$member-${kind.name}',
  workspaceId: 'ws-1',
  memberId: member,
  number: '2026-1-$member',
  period: _period,
  issuedAt: DateTime.utc(2026, 12, 2),
  title: _period,
  lines: kind == InvoiceKind.usage ? const [_extras] : const [_fee],
  totalCents: kind == InvoiceKind.usage ? 7470 : 10000,
  currency: 'EUR',
  memberName: member,
  memberAddress: '',
  workspaceName: 'Atelier',
  workspaceAddress: '',
  issuerName: 'Ada',
  signature: '',
  kind: kind,
);

/// A business that refuses the dry run of a month an invoice already holds, as the server does, and keeps what is sent.
class _Money extends DemoMoney {
  /// What was issued, as member and kind.
  final List<(String, InvoiceKind)> issued = [];
  final Map<String, List<InvoiceLine>> lines = {
    'm-anna': const [_fee, _extras],
    'm-ben': const [_halfFee],
  };

  @override
  DemoInvoiceQueries get invoiceQueries => _queries;
  late final _queries = _Queries(this);

  @override
  DemoInvoiceCommands get invoiceCommands => _commands;
  late final _commands = _Commands(this);
}

/// The bills of [_Money].
class _Queries extends DemoInvoiceQueries {
  _Queries(this._o) : super(_o);
  final _Money _o;

  @override
  Future<({List<InvoiceLine> lines, int totalCents})> previewInvoice({
    required String workspaceId,
    required String memberId,
    required String period,
  }) async {
    final lines = _o.lines[memberId]!;
    return (lines: lines, totalCents: lines.fold(0, (sum, l) => sum + l.amountCents));
  }

  @override
  Future<List<String>> invoiceIssueReadiness({
    required String workspaceId,
    required String memberId,
    required String period,
    InvoiceKind kind = InvoiceKind.full,
    String? replacesId,
    String correctionReason = '',
  }) async {
    final standing = _o.invoices.where((i) => i.memberId == memberId && i.period == period && !i.isVoided);
    if (standing.any((i) => i.kind == kind || i.kind == InvoiceKind.full || kind == InvoiceKind.full)) {
      throw const PostgrestException(message: 'period already invoiced for this member', code: DkCode.dki07);
    }
    return const [];
  }
}

/// Keeps what is issued, and issues nothing.
class _Commands extends DemoInvoiceCommands {
  _Commands(this._o) : super(_o);
  final _Money _o;

  @override
  Future<String> issueInvoiceWithReceipt(InvoiceIssueCommand command) async => _keep(command.memberId, command.kind);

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
  }) async => _keep(memberId, kind);

  String _keep(String memberId, InvoiceKind kind) {
    _o.issued.add((memberId, kind));
    return 'made-$memberId';
  }
}

Member _member(String id) =>
    Member(id: id, workspaceId: 'ws-1', userId: 'u-$id', isAdmin: false, isOwner: false, status: MemberStatus.active);

/// Shows [home] in December, with Anna and Ben as the members of the business.
Future<void> _pump(WidgetTester tester, _Money money, Widget home, {List<ToInvoiceEntry> entries = const []}) async {
  await pumpApp(
    tester,
    home,
    size: const Size(900, 1400),
    overrides: [
      ...standardTestOverrides(
        money: money,
        workspace: FakeWorkspaceRepository.withWorkspace(),
        clock: FixedClock(DateTime.utc(2026, 12, 10, 9)),
      ),
      workspaceMembersProvider.overrideWith((ref) async => [_member('m-anna'), _member('m-ben')]),
      memberNamesProvider.overrideWith((ref) async => {'m-anna': 'Anna', 'm-ben': 'Ben'}),
      if (entries.isNotEmpty)
        invoicingOverviewProvider.overrideWith(
          (ref) async => (period: _period, toInvoice: entries, open: const <OpenInvoiceEntry>[], unchecked: const <String>{}),
        ),
    ],
  );
  await tester.pumpAndSettle();
}

/// Opens the single invoice for Anna's month.
Future<void> _openForm(WidgetTester tester, _Money money) async {
  await _pump(
    tester,
    money,
    Scaffold(
      body: Consumer(
        builder: (context, ref, _) {
          ref
            ..watch(currentWorkspaceProvider)
            ..watch(workspaceMembersProvider);
          return TextButton(
            onPressed: () => unawaited(showInvoiceIssueSheet(context, ref, memberId: 'm-anna', period: _period)),
            child: const Text('open'),
          );
        },
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

final _submit = find.byKey(const ValueKey('invoice-submit'));
final _issueMonth = find.byKey(const ValueKey('invoice-month-issue'));

/// Whether the button found by [button] can be pressed.
bool _on(WidgetTester tester, Finder button) => tester
    .widget<ButtonStyleButton>(find.descendant(of: button, matching: find.bySubtype<ButtonStyleButton>(), matchRoot: true))
    .enabled;

void main() {
  test('the business stands as the issuer where the customer pressed the button', () {
    final bought = _invoice('m-anna', InvoiceKind.usage).copyWith(issuerName: 'Anna', issuerMemberId: 'm-anna');
    expect(bought.shownIssuer, 'Atelier');
    expect(bought.copyWith(issuerName: 'Ada', issuerMemberId: 'm-ada').shownIssuer, 'Ada');
    expect(bought.issuerName, 'Anna', reason: 'what is stored is signed and stays');
  });

  group('the part of a month a document states', () {
    const month = (lines: [_fee, _extras], totalCents: 17470);

    test('is its fee alone, its extras alone, or both', () {
      expect(billPartOf(month, InvoiceKind.subscription).totalCents, 10000);
      expect(billPartOf(month, InvoiceKind.usage).totalCents, 7470);
      expect(billPartOf(month, InvoiceKind.full).totalCents, 17470);
    });

    test('of 0.00 is stated as it is', () {
      const free = (lines: [InvoiceLine(kind: 'service', label: 'Free trial', amountCents: 0)], totalCents: 0);
      expect(billPartOf(free, InvoiceKind.full).lines, hasLength(1));
      expect(billPartOf(free, InvoiceKind.usage).lines, hasLength(1));
      expect(billPartOf(free, InvoiceKind.subscription).lines, isEmpty);
    });

    test('is a credit of its own beside the fee, and nothing once invoices hold the whole month', () {
      // 50.00 of fee and 87.50 of expense: 87.50 come back beside the fee, 37.50 when one document holds both.
      const both = (lines: [_halfFee, _expense], totalCents: -3750);
      expect(billPartOf(both, InvoiceKind.usage).lines, [_expense]);
      expect(billPartOf(both, InvoiceKind.usage).totalCents, -8750);
      expect(billPartOf(both, InvoiceKind.subscription).totalCents, 5000);
      expect(billPartOf(both, InvoiceKind.full).totalCents, -3750);
      expect(billPartOf(both, null).lines, isEmpty);
    });
  });

  testWidgets('the assistant checks and issues the fees beside the invoices of the extras', (tester) async {
    final money = _Money()..invoices.addAll([_invoice('m-anna', InvoiceKind.usage), _invoice('m-ben', InvoiceKind.usage)]);
    const entries = <ToInvoiceEntry>[
      (memberId: 'm-anna', name: 'Anna', totalCents: 10000, kind: InvoiceKind.subscription, wasMember: null),
      (memberId: 'm-ben', name: 'Ben', totalCents: 5000, kind: InvoiceKind.subscription, wasMember: null),
    ];
    await _pump(
      tester,
      money,
      InvoiceMonthFlow(
        period: _period,
        entries: entries,
        currency: 'EUR',
        workspaceId: 'ws-1',
        onFixCustomer: (_) async {},
        onFixBusiness: () async {},
      ),
      entries: entries,
    );
    expect(find.byKey(const ValueKey('invoice-month-unchecked-count')), findsNothing);
    expect(find.descendant(of: _issueMonth, matching: find.textContaining('150.00')), findsOneWidget);
    expect(_on(tester, _issueMonth), isTrue);
    await tester.tap(_issueMonth);
    await tester.pumpAndSettle();
    expect(money.issued, [('m-anna', InvoiceKind.subscription), ('m-ben', InvoiceKind.subscription)]);
  });

  testWidgets('the single invoice offers and issues the fee alone once the extras are invoiced', (tester) async {
    final money = _Money()..invoices.add(_invoice('m-anna', InvoiceKind.usage));
    await _openForm(tester, money);
    expect(find.descendant(of: _submit, matching: find.textContaining('100.00')), findsOneWidget);
    expect(find.textContaining('174.70'), findsNothing);
    await tester.ensureVisible(_submit);
    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(money.issued, [('m-anna', InvoiceKind.subscription)]);
  });

  testWidgets('the single invoice offers the extras alone once the fee is invoiced', (tester) async {
    await _openForm(tester, _Money()..invoices.add(_invoice('m-anna', InvoiceKind.subscription)));
    expect(find.descendant(of: _submit, matching: find.textContaining(RegExp(r'(?<!\d)74\.70'))), findsOneWidget);
  });

  testWidgets('a page and a print of an invoice its customer bought name the business as the issuer', (tester) async {
    final bought = _invoice('m-anna', InvoiceKind.usage).copyWith(issuerName: 'Anna', issuerMemberId: 'm-anna');
    late String printed;
    await _pump(
      tester,
      _Money()..invoices.add(bought),
      Consumer(
        builder: (context, ref, _) {
          ref.watch(workspaceMembersProvider);
          printed = invoicePrintPeopleOf(ref, bought).issuedBy;
          return SingleChildScrollView(child: InvoiceDetailsSection(invoice: bought));
        },
      ),
    );
    await tester.tap(find.byType(ExpansionTile).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('by Atelier'), findsOneWidget);
    expect(find.textContaining('by Anna'), findsNothing);
    expect(printed, 'Atelier');
  });

  testWidgets('a month all of which is invoiced says so and cannot be issued', (tester) async {
    await _openForm(
      tester,
      _Money()..invoices.addAll([_invoice('m-anna', InvoiceKind.usage), _invoice('m-anna', InvoiceKind.subscription)]),
    );
    expect(find.byKey(const ValueKey('invoice-preview-invoiced')), findsOneWidget);
    expect(_on(tester, _submit), isFalse);
  });

  testWidgets('before a period is closed a credit hides no fee: 100.00 open for Anna, nothing for Ben', (tester) async {
    // Anna's 100.00 stand beside 87.50 of expense, and Ben has 87.50 of expense alone: together -75.00.
    final money = _Money()
      ..lines['m-anna'] = const [_fee, _expense]
      ..lines['m-ben'] = const [_expense];
    final days = (workspaceId: 'ws-1', from: DateTime(2026, 11), to: DateTime(2026, 11, 30));
    AsyncValue<Object?>? open;
    await _pump(tester, money, Consumer(builder: (context, ref, _) {
      open = ref.watch(closingOpenFeesProvider(days));
      return const SizedBox();
    }));
    expect(open?.value, (people: 1, cents: 10000, known: true));
  });

  testWidgets('a month with an expense alone is offered and issued: 87.50 come back to the customer', (tester) async {
    final money = _Money()..lines['m-anna'] = const [_expense];
    await _openForm(tester, money);
    expect(find.byKey(const ValueKey('invoice-preview-empty')), findsNothing);
    expect(_on(tester, _submit), isTrue);
    await tester.ensureVisible(_submit);
    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(money.issued, [('m-anna', InvoiceKind.full)]);
  });
}
