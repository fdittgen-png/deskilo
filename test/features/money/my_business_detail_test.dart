// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4167 -- the rows behind a figure of My businesses: invoices and obligations
// paged with the server's own continuation, a failure with Try again, a refusal
// said, and the amount of each row in its own currency. No row is dropped or
// repeated between pages, and a failed page is not an empty list.
import 'package:deskilo/core/backend/operation_context.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/features/money/domain/business_payables.dart';
import 'package:deskilo/features/money/domain/business_receivables.dart';
import 'package:deskilo/features/money/domain/purchase_obligation.dart';
import 'package:deskilo/features/money/domain/supplier_balance.dart';
import 'package:deskilo/features/money/domain/supplier_payables_page.dart';
import 'package:deskilo/features/money/presentation/widgets/business_detail_sheet.dart';
import 'package:deskilo/features/money/providers/business_receivables_providers.dart';
import 'package:deskilo/features/money/providers/recorded_purchases.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/recording_switch.dart';

ReceivableInvoiceRow _row(String id, int due) => ReceivableInvoiceRow(
  invoiceId: id,
  number: 'N-$id',
  issuedAt: DateTime.utc(2026, 10),
  dueOn: null,
  memberName: 'Customer $id',
  currency: 'EUR',
  totalCents: due,
  stillDueCents: due,
  awaitingCents: 0,
  state: ReceivableState.toCollect,
);

class _Receivables implements BusinessReceivablesRepository {
  _Receivables(this._pages);

  final List<Object> _pages; // a page, or an error to throw once
  final afters = <ReceivablesCursor?>[];
  final states = <ReceivableState?>[];
  var _i = 0;

  @override
  Future<BusinessReceivables> summary(String workspaceId) => throw UnimplementedError();

  @override
  Future<ReceivablesPage> page(
    String workspaceId,
    String currency, {
    ReceivableState? state,
    ReceivablesCursor? after,
  }) async {
    afters.add(after);
    states.add(state);
    final next = _pages[_i++];
    if (next is ReceivablesPage) return next;
    throw next as Exception;
  }
}

class _Payables implements BusinessPayablesRepository {
  _Payables(this.page);

  final SupplierPayablesPage page;
  String? kind;

  @override
  Future<List<SupplierBalance>> supplierBalances(String workspaceId) => throw UnimplementedError();

  @override
  Future<MemberReimbursements> memberReimbursements(String workspaceId) => throw UnimplementedError();

  @override
  Future<SupplierPayablesPage> payablesPage(
    String workspaceId,
    String currency, {
    String? creditorKind,
    SupplierPayablesCursor? after,
  }) async {
    kind = creditorKind;
    return page;
  }
}

final _target = WorkspaceTarget.local(installationId: 'inst-1', workspaceId: 'ws-a');

void main() {
  testWidgets('invoices page with the server\'s continuation, none dropped or '
      'repeated, the state asked for goes to the server', (tester) async {
    final repo = _Receivables([
      ReceivablesPage(
        rows: [_row('a', 34200), _row('b', 1000)],
        next: (issuedAt: '2026-10-01T10:00:00Z', id: 'b'),
      ),
      ReceivablesPage(rows: [_row('c', 500)], next: null),
    ]);
    await pumpApp(
      tester,
      Scaffold(
        body: BusinessDetailSheet(
          detail: ReceivablesDetail(_target, 'Studio A', 'EUR', ReceivableState.toCollect),
        ),
      ),
      overrides: [businessReceivablesRepositoryProvider.overrideWithValue(repo)],
      size: const Size(800, 1200),
    );
    await tester.pumpAndSettle();
    expect(find.text('Studio A'), findsOneWidget);
    expect(
      find.text('To collect · EUR'),
      findsOneWidget,
      reason: 'the head says which figure of the page the rows stand behind',
    );
    expect(find.byKey(const ValueKey('business-detail-row-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('business-detail-row-b')), findsOneWidget);
    expect(find.byKey(const ValueKey('business-detail-row-c')), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('business-detail-amount-a'))).data,
      contains('342'),
    );
    await tester.tap(find.byKey(const ValueKey('business-detail-more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('business-detail-row-c')), findsOneWidget);
    expect(find.byKey(const ValueKey('business-detail-more')), findsNothing);
    expect(repo.afters, [null, (issuedAt: '2026-10-01T10:00:00Z', id: 'b')]);
    expect(repo.states, [ReceivableState.toCollect, ReceivableState.toCollect]);
  });

  testWidgets('a failed page is not an empty list: it says so and tries again',
      (tester) async {
    final repo = _Receivables([
      Exception('offline'),
      ReceivablesPage(rows: [_row('a', 100)], next: null),
    ]);
    await pumpApp(
      tester,
      Scaffold(
        body: BusinessDetailSheet(detail: ReceivablesDetail(_target, 'Studio A', 'EUR', null)),
      ),
      overrides: [businessReceivablesRepositoryProvider.overrideWithValue(repo)],
      size: const Size(800, 1200),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('business-detail-failed')), findsOneWidget);
    expect(find.byKey(const ValueKey('business-detail-row-a')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('business-detail-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('business-detail-failed')), findsNothing);
    expect(find.byKey(const ValueKey('business-detail-row-a')), findsOneWidget);
  });

  testWidgets('while the app is being filmed, a row names its customer by an invented name only', (tester) async {
    final repo = _Receivables([
      ReceivablesPage(rows: [_row('a', 100)], next: null),
    ]);
    await pumpApp(
      tester,
      Scaffold(
        body: BusinessDetailSheet(detail: ReceivablesDetail(_target, 'Studio A', 'EUR', null)),
      ),
      overrides: [
        businessReceivablesRepositoryProvider.overrideWithValue(repo),
        recordingSwitch(start: true).override,
      ],
      size: const Size(800, 1200),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Customer a'), findsNothing);
    expect(find.textContaining(recordingName('Customer a', 'Customer a')), findsOneWidget);
  });

  testWidgets('a refused read is said and shows no row', (tester) async {
    final repo = _Receivables([const BusinessReceivablesRefusal()]);
    await pumpApp(
      tester,
      Scaffold(
        body: BusinessDetailSheet(detail: ReceivablesDetail(_target, 'Studio A', 'EUR', null)),
      ),
      overrides: [businessReceivablesRepositoryProvider.overrideWithValue(repo)],
      size: const Size(800, 1200),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('business-detail-refused')), findsOneWidget);
    expect(find.byKey(const ValueKey('business-detail-rows')), findsNothing);
  });

  testWidgets('the creditor kind of a tapped payables line goes to the server',
      (tester) async {
    final repo = _Payables(const SupplierPayablesPage(rows: [], next: null));
    await pumpApp(
      tester,
      Scaffold(
        body: BusinessDetailSheet(detail: PayablesDetail(_target, 'Studio A', 'EUR', CreditorKind.member)),
      ),
      overrides: [businessPayablesRepositoryProvider.overrideWithValue(repo)],
      size: const Size(800, 1200),
    );
    await tester.pumpAndSettle();
    expect(repo.kind, 'member');
    expect(find.text('Expenses owed to members · EUR'), findsOneWidget);
    // an answered empty page is "no rows", not a failure
    expect(find.byKey(const ValueKey('business-detail-failed')), findsNothing);
    expect(find.text('No rows.'), findsOneWidget);
  });

  /// A credit note of 50.00 with 20.00 still to pay back and a payout of 30.00 that waits.
  ReceivableInvoiceRow note({int due = 2000}) => ReceivableInvoiceRow(
    invoiceId: 'n',
    number: 'GS-1',
    issuedAt: DateTime.utc(2026, 10),
    dueOn: null,
    memberName: 'Customer n',
    memberId: 'm-n',
    currency: 'EUR',
    totalCents: -5000,
    stillDueCents: due,
    awaitingCents: 0,
    refundWaitingCents: 3000,
    state: ReceivableState.refundDue,
  );

  for (final filming in [false, true]) {
    testWidgets('the row of a credit note names the payout that waits, in German with large text on a phone'
        '${filming ? ', also while the app is being filmed' : ''}', (tester) async {
      final repo = _Receivables([
        ReceivablesPage(rows: [note(due: 0), _row('a', 100)], next: null),
      ]);
      await pumpApp(
        tester,
        Scaffold(
          body: BusinessDetailSheet(detail: ReceivablesDetail(_target, 'Studio A', 'EUR', ReceivableState.refundDue)),
        ),
        overrides: [
          businessReceivablesRepositoryProvider.overrideWithValue(repo),
          recordingSwitch(start: filming).override,
        ],
        locale: const Locale('de'),
        size: const Size(390, 900),
        textScale: 2,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'nothing runs over the edge');
      final waits = find.textContaining('Auszahlung wartet auf Freigabe');
      expect(waits, findsOneWidget, reason: 'the other row has none that waits');
      expect(tester.widget<Text>(waits).data, contains('30.00'));
    });
  }

  test('the filmed row keeps every figure of the row it stands for', () {
    final row = note(), filmed = recordingReceivable(row);
    expect(filmed.refundWaitingCents, 3000);
    expect(
      (filmed.invoiceId, filmed.number, filmed.totalCents, filmed.stillDueCents, filmed.awaitingCents, filmed.state),
      (row.invoiceId, row.number, row.totalCents, row.stillDueCents, row.awaitingCents, row.state),
    );
    expect(filmed.memberName, isNot(row.memberName));
  });
}
