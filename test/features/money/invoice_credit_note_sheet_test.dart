// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4558 A2 -- the credit note of an issued standalone invoice from its More
// menu, on a phone (390) and a desktop window (1440): offered while a line has
// something left and the feature is on, never beside Cancel once credited; the
// quantities are bounded before anything is sent; a refusal is worded; and a
// lost answer is looked for, then the same lines go again under the SAME
// request id, which the server answers with the credit note already made.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/application/issue_credit_note.dart';
import 'package:deskilo/features/money/application/receivables.dart';
import 'package:deskilo/features/money/domain/credit_note_check.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/domain/previewed_document.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page_parts.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

Map<String, Object?> _snapshot(
  String lineId,
  String quantity,
  int gross, {
  String credits = '',
}) => {
  'kind': 'goods',
  'label': 'Mugs',
  'amount_cents': gross,
  'vat_percent': 0,
  'vat_category': 'S',
  'commercial': {
    'version': 1,
    'line_id': lineId,
    if (credits.isNotEmpty) 'credits_line_id': credits,
    'quantity': quantity,
    'unit': {'code': 'piece', 'un_ece_code': 'C62', 'label': 'pc'},
    'unit_price': {
      'amount': '12',
      'currency': 'EUR',
      'basis': 'net',
      'base_quantity': '1',
    },
    'supply': 'goods',
    'tax_facts': <String, Object?>{},
    'amounts': {
      'currency': 'EUR',
      'net_minor': '$gross',
      'tax_minor': '0',
      'gross_minor': '$gross',
      'rule': 'half_up_per_line',
    },
  },
};

Invoice _invoice(
  String id,
  List<Map<String, Object?>> lines, {
  String? creditOf,
}) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: 'kalo',
  number: 'F-$id',
  issuedAt: DateTime(2026, 11, 30),
  title: '2026-11-30',
  lines: [for (final l in lines) invoiceLineFromSnapshot(l)],
  totalCents: lines.fold(0, (s, l) => s + (l['amount_cents']! as int)),
  currency: 'EUR',
  memberName: 'SASU KaloA',
  memberAddress: '',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: 'Owner',
  signature: 'sig',
  source: 'standalone',
  creditOfInvoiceId: creditOf,
);

final _sale = _invoice('1', [_snapshot('l-1', '3', 3600)]);

Receivable _receivable() => Receivable(
  invoiceId: '1',
  customerId: 'kalo',
  customerName: 'SASU KaloA',
  number: 'F-1',
  currency: 'EUR',
  totalMinor: 3600,
  openMinor: 3600,
  issuedOn: DateTime(2026, 11, 30),
  stage: ReceivableStage.open,
  dueOn: DateTime(2026, 12, 30),
);

class _Commands implements StandaloneInvoiceCommands {
  final List<String> sent = [];
  Object? failWith;

  @override
  Future<CreditNotePreview> previewCreditNote({
    required String workspaceId,
    required String invoiceId,
    required List<({String lineId, String quantity})> lines,
    CreditNoteGoods? goods,
  }) => throw UnimplementedError();

  @override
  Future<StandaloneIssued> issueCreditNote({
    required String workspaceId,
    required String invoiceId,
    required String requestId,
    required List<({String lineId, String quantity})> lines,
    String? reason,
    CreditNoteGoods? goods,
  }) async {
    sent.add(
      '$requestId|${lines.map((l) => '${l.lineId}:${l.quantity}').join(',')}',
    );
    final e = failWith;
    if (e != null) Error.throwWithStackTrace(e, StackTrace.current);
    return StandaloneIssued(
      invoiceId: 'cn-1',
      number: 'AV-0001',
      replayed: sent.length > 1,
    );
  }

  @override
  Future<StandaloneIssued> issue({
    required String workspaceId,
    required String draftId,
    required int revision,
    required String requestId,
  }) => throw UnimplementedError();

  @override
  Future<StandaloneSaved> saveDraft({
    required String workspaceId,
    required StandaloneDraft draft,
  }) => throw UnimplementedError();

  @override
  Future<PreviewedDocument> preview({
    required String workspaceId,
    required String draftId,
    required int revision,
  }) => throw UnimplementedError();
}

const _sizes = {'phone': Size(390, 1200), 'desktop': Size(1440, 1000)};

Future<_Commands> _pump(
  WidgetTester tester,
  Size size, {
  List<Invoice>? invoices,
  bool featureOn = true,
}) async {
  final commands = _Commands();
  await pumpApp(
    tester,
    Scaffold(
      body: Align(
        alignment: Alignment.topRight,
        child: InvoiceMoreMenu(invoice: _sale, receivable: _receivable()),
      ),
    ),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      invoiceMatchesProvider.overrideWith((ref) async => const {}),
      dunningRulesProvider.overrideWith((ref) async => const DunningRules()),
      invoiceTransmissionsProvider.overrideWith((ref) async => const {}),
      invoiceRemindersProvider.overrideWith((ref) async => const {}),
      invoicesProvider.overrideWith((ref) async => invoices ?? [_sale]),
      enabledFeaturesSyncProvider.overrideWithValue({
        WorkspaceFeature.standaloneInvoicing,
        if (featureOn) WorkspaceFeature.invoiceCreditNotes,
      }),
      creditNoteIssuanceProvider.overrideWithValue(
        CreditNoteIssuance(commands, DemoMoney().invoiceQueries),
      ),
    ],
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('invoice-page-more')));
  await tester.pumpAndSettle();
  return commands;
}

Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('invoice-more-credit-note')));
  await tester.pumpAndSettle();
}

Future<void> _submit(WidgetTester tester) async {
  await tester.ensureVisible(
    find.byKey(const ValueKey('invoice-credit-submit')),
  );
  await tester.tap(find.byKey(const ValueKey('invoice-credit-submit')));
  await tester.pumpAndSettle();
}

/// A few frames, for a screen with a mark that keeps turning.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

final _qty = find.byKey(const ValueKey('invoice-credit-qty-l-1'));

void main() {
  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    group('on a $name', () {
      testWidgets(
        'one of three mugs is credited: the line, sent once, and the credit note named',
        (tester) async {
          final commands = await _pump(tester, size);
          expect(
            find.byKey(const ValueKey('invoice-more-cancel')),
            findsOneWidget,
          );
          await _openSheet(tester);
          expect(find.text('Credit note for F-1'), findsOneWidget);
          expect(find.textContaining('up to 3 pc'), findsOneWidget);
          await tester.enterText(_qty, '1');
          await _submit(tester);
          expect(commands.sent, hasLength(1));
          expect(commands.sent.single, endsWith('|l-1:1'));
          expect(find.text('Credit note AV-0001 issued.'), findsOneWidget);
        },
      );

      testWidgets(
        'more than is left is refused before anything is sent; "everything left" fills it',
        (tester) async {
          final commands = await _pump(tester, size);
          await _openSheet(tester);
          await tester.enterText(_qty, '4');
          await _submit(tester);
          expect(
            find.text('At most 3 pc can still be credited.'),
            findsOneWidget,
          );
          expect(commands.sent, isEmpty);
          await tester.tap(find.byKey(const ValueKey('invoice-credit-all')));
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<TextField>(
                  find.descendant(of: _qty, matching: find.byType(TextField)),
                )
                .controller!
                .text,
            '3',
          );
        },
      );

      testWidgets(
        'a refusal is worded: the invoice was marked erroneous meanwhile',
        (tester) async {
          final commands = await _pump(tester, size);
          commands.failWith = const PostgrestException(
            message: 'invoice already voided',
            code: DkCode.dki03,
            details: '{"reason": "voided"}',
          );
          await _openSheet(tester);
          await tester.enterText(_qty, '1');
          await _submit(tester);
          expect(
            find.text(
              'This invoice was marked erroneous meanwhile, so it can no longer be credited.',
            ),
            findsOneWidget,
          );
        },
      );

      testWidgets(
        'a lost answer is looked for first, then the same lines go once more under the same request',
        (tester) async {
          final commands = await _pump(tester, size);
          commands.failWith = const JsonShapeException(
            'rpc',
            'invoice_id',
            'String',
            'null',
          );
          await _openSheet(tester);
          await tester.enterText(_qty, '1');
          // the sheet keeps its saving mark turning under the dialog: step the frames
          await tester.ensureVisible(
            find.byKey(const ValueKey('invoice-credit-submit')),
          );
          await tester.tap(find.byKey(const ValueKey('invoice-credit-submit')));
          await _frames(tester);
          // only looking is offered; the receipt is not there yet
          await tester.tap(
            find.byKey(const ValueKey('invoice-action-check-again')),
          );
          await _frames(tester);
          expect(
            find.byKey(const ValueKey('invoice-action-unknown-close')),
            findsOneWidget,
          );
          await tester.tap(
            find.byKey(const ValueKey('invoice-action-unknown-close')),
          );
          await tester.pumpAndSettle();
          expect(
            find.textContaining(
              'Sending the same lines again never credits twice.',
            ),
            findsOneWidget,
          );
          expect(
            tester
                .widget<TextField>(
                  find.descendant(of: _qty, matching: find.byType(TextField)),
                )
                .enabled,
            isFalse,
            reason: 'the lines are locked until the answer is known',
          );
          commands.failWith = null;
          await _submit(tester);
          expect(commands.sent, hasLength(2));
          expect(
            commands.sent.first,
            commands.sent.last,
            reason: 'the same request id and lines',
          );
          expect(find.text('Credit note AV-0001 issued.'), findsOneWidget);
        },
      );

      testWidgets('the sheet\'s controls are labelled targets of 48', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, size);
        await _openSheet(tester);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      });
    });
  }

  testWidgets(
    'a credited invoice offers the rest, never Cancel beside its credit notes',
    (tester) async {
      final credit = _invoice('2', [
        _snapshot('c-1', '1', -1200, credits: 'l-1'),
      ], creditOf: '1');
      await _pump(tester, _sizes['phone']!, invoices: [_sale, credit]);
      expect(find.byKey(const ValueKey('invoice-more-cancel')), findsNothing);
      await _openSheet(tester);
      expect(find.textContaining('up to 2 pc'), findsOneWidget);
    },
  );

  testWidgets('with the feature off, no credit note is offered', (
    tester,
  ) async {
    await _pump(tester, _sizes['phone']!, featureOn: false);
    expect(
      find.byKey(const ValueKey('invoice-more-credit-note')),
      findsNothing,
    );
  });
}
