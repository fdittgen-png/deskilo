// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Proof of transport" on the page of an invoice for goods without VAT: what is missing and until when, a paper recorded and
// withdrawn, each refusal in words, and what a cancelled invoice, a newer server and somebody who may only read get to see.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/money/standalone/demo_goods_proofs.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/goods_proof.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page.dart';
import 'package:deskilo/features/money/presentation/widgets/goods_proof_sheets.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart' show goodsProofsRepositoryProvider;
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/help_symbol.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _ws = 'ws-1';

Finder _key(String key) => find.byKey(ValueKey(key));

/// An issued invoice whose goods went [ways], each (kind, to, sender).
Invoice _invoice(List<(String, String, String)> ways, {bool voided = false}) => Invoice.fromRow({
  'id': 'F-1', 'workspace_id': _ws, 'member_id': 'c-1', 'issuer_member_id': 'm-1', 'number': 'F-1', 'issued_at': '2026-01-20T09:00:00Z',
  'period': '2026-01', 'title': 'Goods', 'total_cents': 3000, 'currency': 'EUR', 'member_name': 'Hafen GmbH', 'member_address': '',
  'workspace_name': 'Atelier', 'workspace_address': '', 'issuer_name': 'Ada', 'signature': '',
  'voided_at': voided ? '2026-01-21T09:00:00Z' : null,
  'lines': [
    if (ways.isEmpty) {'label': 'Mugs', 'amount_cents': 3000},
    for (final (kind, to, sender) in ways)
      {'label': 'Mugs', 'amount_cents': 3000, 'commercial': {'schema_version': 1, 'version': 1, 'supply': 'goods', 'line_id': 'l-$to', 'tax_facts': {
        'free_of_vat': {'kind': kind, 'from': 'FR', 'to': to, 'sender': sender, 'delivered_on': '2026-01-20'}}}},
  ],
}, clock: (at) => at);

/// The proofs of the Demo with what a test makes of its answers: a refusal, a failed read, an answer of its own.
class _Proofs implements GoodsProofsRepository {
  _Proofs(Invoice invoice) : _demo = DemoGoodsProofs(() => null, () => DateTime(2026, 3, 2, 10), () => [invoice]);

  final DemoGoodsProofs _demo;
  String? refuses;
  bool fails = false;
  InvoiceGoodsProofs Function(InvoiceGoodsProofs)? tells;
  int reads = 0;

  InvoiceGoodsProofs _told(InvoiceGoodsProofs p) => tells?.call(p) ?? p;

  /// Refuses a write as the server does, with the detail a test names.
  void _mayRefuse() {
    if (refuses case final detail?) throw PostgrestException(message: 'no', code: detail == 'right' ? DkCode.dkn01 : DkCode.dkq25, details: detail);
  }

  @override
  Future<InvoiceGoodsProofs> ofInvoice(String workspaceId, String invoiceId) async {
    reads++;
    if (fails) throw StateError('no answer');
    return _told(await _demo.ofInvoice(workspaceId, invoiceId));
  }

  @override
  Future<InvoiceGoodsProofs> record(String workspaceId, String invoiceId, GoodsProofEntry entry) async {
    _mayRefuse();
    return _told(await _demo.record(workspaceId, invoiceId, entry));
  }

  @override
  Future<InvoiceGoodsProofs> withdraw(String workspaceId, String proofId, String reason) async {
    _mayRefuse();
    return _told(await _demo.withdraw(workspaceId, proofId, reason));
  }

  @override
  Future<List<InvoiceProofsWaiting>> missing(String workspaceId) => _demo.missing(workspaceId);
}

/// Opens the page of [invoice] over [proofs].
Future<void> _open(WidgetTester tester, Invoice invoice, _Proofs proofs) async {
  await pumpApp(
    tester,
    InvoicePage(invoiceId: invoice.id),
    overrides: [
      ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), clock: FixedClock(DateTime(2026, 3, 2, 12))),
      invoicesProvider.overrideWith((ref) async => [invoice]),
      invoiceMatchesProvider.overrideWith((ref) async => const {}),
      goodsProofsRepositoryProvider.overrideWithValue(proofs),
    ],
  );
  await tester.binding.setSurfaceSize(const Size(500, 4000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpAndSettle();
}

/// Taps the control [key] and waits until the page stands still.
Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key).last);
  await tester.tap(_key(key).last);
  await tester.pumpAndSettle();
}

/// Types [text] into the field [key].
Future<void> _type(WidgetTester tester, String key, String text) =>
    tester.enterText(find.descendant(of: _key(key), matching: find.byType(EditableText)), text);

/// Chooses [label] in the list [key].
Future<void> _choose(WidgetTester tester, String key, String label) async {
  await _press(tester, key);
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

/// Fills the open sheet with a paper of the kind [kind] and saves it.
Future<void> _save(WidgetTester tester, String kind, String issuer, {String? number = 'R-1'}) async {
  await _choose(tester, 'goods-proof-kind', kind);
  await _type(tester, 'goods-proof-issuer', issuer);
  if (number != null) await _type(tester, 'goods-proof-reference', number);
  await _type(tester, 'goods-proof-day', '2/1/2026');
  await _press(tester, 'goods-proof-save');
}

void main() {
  testWidgets('inside the Union the papers are asked for by the 10th, recorded one by one, and then nothing is missing', (tester) async {
    final invoice = _invoice([('union', 'DE', 'customer')]);
    await _open(tester, invoice, _Proofs(invoice));
    expect(find.text('PROOF OF TRANSPORT'), findsOneWidget);
    expect(helpSymbol('Proof of transport', 'user.money.goods-proofs'), findsOneWidget);
    expect(find.textContaining('Germany'), findsWidgets);
    expect(find.textContaining(RegExp(r'To have by .*10')), findsOneWidget);
    expect(_key('goods-proof-missing-DE-two_papers'), findsOneWidget);
    expect(_key('goods-proof-missing-DE-customer_statement'), findsOneWidget);

    await _press(tester, 'goods-proof-add');
    expect(_key('goods-proof-country'), findsNothing, reason: 'the goods went to one country');
    expect(_key('goods-proof-keep'), findsOneWidget);
    expect(_key('goods-proof-two'), findsOneWidget);
    await _save(tester, 'Transport document', 'Nord Fracht');
    expect(find.textContaining('Nord Fracht'), findsOneWidget);
    expect(_key('goods-proof-missing-DE-second_paper'), findsOneWidget);

    await _press(tester, 'goods-proof-add');
    await _save(tester, 'Payment of the transport', 'Banque du Sud', number: 'P-7');
    await _press(tester, 'goods-proof-add');
    await _choose(tester, 'goods-proof-kind', 'Customer’s written statement');
    expect(_key('goods-proof-reference'), findsNothing, reason: 'a letter of the customer has no number');
    await _type(tester, 'goods-proof-issuer', 'Hafen GmbH');
    await _type(tester, 'goods-proof-day', '2/1/2026');
    await _press(tester, 'goods-proof-save');
    expect(find.text('Nothing is missing.'), findsOneWidget);
    expect(find.textContaining('To have by'), findsNothing);
    expect(find.textContaining('Recorded on'), findsNWidgets(3));
  });

  testWidgets('an export shows the day of the delivery and claims no time limit', (tester) async {
    final invoice = _invoice([('export', 'CH', 'business')]);
    await _open(tester, invoice, _Proofs(invoice));
    expect(find.textContaining(RegExp(r'Delivered on .*20')), findsOneWidget);
    expect(find.textContaining('To have by'), findsNothing);
    expect(_key('goods-proof-missing-CH-exit_certificate'), findsOneWidget);
    await _press(tester, 'goods-proof-add');
    expect(_key('goods-proof-other'), findsNothing);
    await _choose(tester, 'goods-proof-kind', 'Another paper');
    expect(find.textContaining('you take the responsibility that your authority accepts'), findsOneWidget);
    await _type(tester, 'goods-proof-issuer', 'Zoll Basel');
    await _type(tester, 'goods-proof-reference', 'Z-1');
    await _type(tester, 'goods-proof-day', '2/1/2026');
    await _press(tester, 'goods-proof-save');
    expect(find.text('Nothing is missing.'), findsOneWidget);
  });

  testWidgets('goods that went to two countries are asked for each, and the paper names its own', (tester) async {
    final invoice = _invoice([('union', 'DE', 'business'), ('union', 'AT', 'business')]);
    await _open(tester, invoice, _Proofs(invoice));
    await _press(tester, 'goods-proof-add');
    await _choose(tester, 'goods-proof-country', 'Austria');
    await _save(tester, 'Transport document', 'Nord Fracht');
    expect(_key('goods-proof-missing-AT-second_paper'), findsOneWidget);
    expect(_key('goods-proof-missing-DE-two_papers'), findsOneWidget);
  });

  testWidgets('a paper is withdrawn with a reason, asked once, and stays readable', (tester) async {
    final invoice = _invoice([('export', 'CH', 'business')]);
    final proofs = _Proofs(invoice);
    final id = (await proofs.record(_ws, 'F-1', (
      to: null, kind: GoodsProofKind.exitCertificate, issuer: 'Zoll Basel', reference: 'Z-1', paperOn: DateTime(2026, 2), note: '', //
    ))).records.single.id;
    await _open(tester, invoice, proofs);
    expect(find.text('Nothing is missing.'), findsOneWidget);
    await _press(tester, 'goods-proof-withdraw-$id');
    await _press(tester, 'goods-proof-withdraw-save');
    expect(find.textContaining('Say in a few words'), findsOneWidget);
    await _type(tester, 'goods-proof-reason', 'A wrong number');
    await _press(tester, 'goods-proof-withdraw-save');
    expect(find.textContaining('A wrong number'), findsOneWidget);
    expect(find.textContaining('Zoll Basel'), findsOneWidget);
    expect(_key('goods-proof-withdraw-$id'), findsNothing);
    expect(_key('goods-proof-missing-CH-exit_certificate'), findsOneWidget);
  });

  testWidgets('a cancelled invoice shows its papers and asks for nothing', (tester) async {
    final invoice = _invoice([('export', 'CH', 'business')], voided: true);
    final proofs = _Proofs(invoice)
      ..tells = (p) => InvoiceGoodsProofs(may: p.may, asks: p.asks, ways: p.ways, records: [
        GoodsProofRecord(id: 'p-1', to: 'CH', kind: GoodsProofKind.otherAccepted, issuer: 'Zoll Basel', reference: 'Z-1',
            paperOn: DateTime(2026, 2), note: '', by: 'Ada', on: DateTime(2026, 2, 2)),
      ]);
    await _open(tester, invoice, proofs);
    expect(find.textContaining('Zoll Basel'), findsOneWidget);
    expect(_key('goods-proof-closed'), findsOneWidget);
    expect(_key('goods-proof-missing-CH-exit_certificate'), findsNothing);
    expect(_key('goods-proof-add'), findsNothing);
    expect(_key('goods-proof-withdraw-p-1'), findsNothing);
  });

  testWidgets('what a newer server says is told as such, and who may only read gets no buttons', (tester) async {
    final invoice = _invoice([('union', 'DE', 'business')]);
    final proofs = _Proofs(invoice)
      ..tells = (p) => InvoiceGoodsProofs(may: false, asks: true, ways: [
        GoodsProofWay(kind: 'union', from: 'FR', to: 'DE', sender: 'business', deliveredOn: DateTime(2026, 1, 20), day: DateTime(2026, 2, 10),
            due: true, kinds: const [GoodsProofKind.transport], missing: const [null]),
      ], records: [
        GoodsProofRecord(id: 'p-1', to: 'DE', kind: null, issuer: 'Nord Fracht', reference: 'N-1',
            paperOn: DateTime(2026, 2), note: 'Pallet 3', by: 'Ada', on: DateTime(2026, 2, 2)),
      ]);
    await _open(tester, invoice, proofs);
    expect(_key('goods-proof-missing-DE-unknown'), findsOneWidget);
    expect(find.textContaining('newer version'), findsNWidgets(2));
    expect(find.textContaining('Recorded by Ada'), findsOneWidget);
    expect(find.textContaining('Pallet 3'), findsOneWidget);
    expect(_key('goods-proof-add'), findsNothing);
    expect(_key('goods-proof-withdraw-p-1'), findsNothing);
  });

  for (final (detail, words) in [
    ('way', 'did not go to this country'),
    ('kind', 'does not prove this delivery'),
    ('issuer', 'who issued the paper'),
    ('reference', 'number of the paper'),
    ('day', 'day of the paper'),
    ('note', 'note is too long'),
    ('closed', 'cancelled or credited in full'),
    ('unknown', 'no longer recorded'),
    ('append_only', 'cannot be changed'),
    ('right', 'may not'),
  ]) {
    testWidgets('a paper refused with "$detail" says why and keeps what was typed', (tester) async {
      final invoice = _invoice([('union', 'DE', 'business')]);
      await _open(tester, invoice, _Proofs(invoice)..refuses = detail);
      await _press(tester, 'goods-proof-add');
      await _save(tester, 'Transport document', 'Nord Fracht');
      expect(find.textContaining(words), findsOneWidget);
      expect(find.text('Nord Fracht'), findsOneWidget);
    });
  }

  /// Opens a sheet alone with [open], over [proofs].
  Future<void> sheet(WidgetTester tester, _Proofs proofs, Future<bool> Function(BuildContext) open) async {
    await pumpApp(
      tester,
      Scaffold(body: Builder(builder: (context) => TextButton(onPressed: () => open(context), child: const Text('open')))),
      overrides: [goodsProofsRepositoryProvider.overrideWithValue(proofs)],
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('nothing is sent before the country, the kind and the day are said', (tester) async {
    final invoice = _invoice([('union', 'DE', 'business'), ('export', 'CH', 'business')]);
    final proofs = _Proofs(invoice);
    final ways = (await proofs.ofInvoice(_ws, 'F-1')).ways;
    await sheet(tester, proofs, (context) =>
        showGoodsProofSheet(context, (workspaceId: _ws, invoiceId: 'F-1'), ways, today: DateTime(2026, 3, 2)));
    await _press(tester, 'goods-proof-save');
    expect(find.text('Choose the country the goods went to.'), findsOneWidget);
    await _choose(tester, 'goods-proof-country', 'Germany');
    await _press(tester, 'goods-proof-save');
    expect(find.text('Choose the kind of paper.'), findsOneWidget);
    await _choose(tester, 'goods-proof-kind', 'Transport document');
    await _press(tester, 'goods-proof-save');
    expect(find.textContaining('Give the day of the paper.'), findsOneWidget);
    // a transport document proves no export: the kind is asked again
    await _choose(tester, 'goods-proof-country', 'Switzerland');
    await _press(tester, 'goods-proof-save');
    expect(find.text('Choose the kind of paper.'), findsOneWidget);
    expect((await proofs.ofInvoice(_ws, 'F-1')).records, isEmpty);
  });

  testWidgets('a paper that is gone cannot be withdrawn, and the reason stays', (tester) async {
    final proofs = _Proofs(_invoice([('union', 'DE', 'business')]));
    await sheet(tester, proofs, (context) => showGoodsProofWithdrawal(context, _ws, 'gone'));
    await _type(tester, 'goods-proof-reason', 'A wrong number');
    await _press(tester, 'goods-proof-withdraw-save');
    expect(find.text('This paper is no longer recorded here.'), findsOneWidget);
    expect(find.text('A wrong number'), findsOneWidget);
  });

  testWidgets('a failed read is said with a way to try again', (tester) async {
    final invoice = _invoice([('union', 'DE', 'business')]);
    final proofs = _Proofs(invoice)..fails = true;
    await _open(tester, invoice, proofs);
    proofs.fails = false;
    await _press(tester, 'goods-proofs-retry');
    expect(_key('goods-proof-missing-DE-two_papers'), findsOneWidget);
  });

  testWidgets('an invoice without such goods asks the server nothing', (tester) async {
    final invoice = _invoice(const []);
    final proofs = _Proofs(invoice);
    await _open(tester, invoice, proofs);
    expect(_key('goods-proofs'), findsNothing);
    expect(proofs.reads, 0);
  });
}
