// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo keeps the papers of goods invoiced without VAT as the server does: only added to, withdrawn with a reason, and the
// invoice never changes.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/money/standalone/demo_goods_proofs.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/features/money/domain/goods_proof.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _ws = 'ws-1';

/// An issued invoice [id] whose goods went [ways], each (kind, to, sender, day of the delivery).
Invoice _invoice(String id, List<(String, String, String, String)> ways, {String from = 'FR', int cents = 3000, String? creditOf, bool voided = false}) =>
    Invoice.fromRow({
      'id': id, 'workspace_id': _ws, 'member_id': 'c-1', 'issuer_member_id': 'm-1', 'number': id, 'issued_at': '2026-01-20T09:00:00Z',
      'period': '2026-01', 'title': 'Goods', 'total_cents': cents, 'currency': 'EUR', 'member_name': 'Hafen GmbH', 'member_address': '',
      'workspace_name': 'Atelier', 'workspace_address': '', 'issuer_name': 'Ada', 'signature': '', 'credit_of_invoice_id': creditOf,
      'voided_at': voided ? '2026-01-21T09:00:00Z' : null,
      'lines': [
        for (final (kind, to, sender, day) in ways)
          {'label': 'Mugs', 'amount_cents': cents, 'commercial': {'schema_version': 1, 'version': 1, 'supply': 'goods', 'line_id': 'l-$to', 'tax_facts': {
            'free_of_vat': {'kind': kind, 'from': from, 'to': to, 'sender': sender, 'delivered_on': day}}}},
      ],
    }, clock: (at) => at);

/// A paper as a person writes it down.
GoodsProofEntry _paper(GoodsProofKind kind, String issuer, {String reference = 'R-1', DateTime? on}) =>
    (to: null, kind: kind, issuer: issuer, reference: reference, paperOn: on ?? DateTime(2026, 2), note: '');

/// Expects the refusal of a paper with [detail].
Matcher _refused(String detail) => throwsA(isA<PostgrestException>().having((e) => '${e.code} ${e.details}', 'refusal', '${DkCode.dkq25} $detail'));

void main() {
  late List<Invoice> invoices;
  late DemoGoodsProofs proofs;
  setUp(() {
    invoices = [
      _invoice('F-1', [('union', 'DE', 'business', '2026-01-20')]),
      _invoice('F-2', [('export', 'CH', 'business', '2026-01-31')]),
      _invoice('F-3', [('union', 'DE', 'customer', '2025-12-31'), ('union', 'AT', 'customer', '2025-12-31')]),
      _invoice('F-4', [('union', 'FR', 'business', '2026-01-20')], from: 'DE'),
      _invoice('F-5', const []),
    ];
    proofs = DemoGoodsProofs(() => null, () => DateTime(2026, 3, 2, 10), () => invoices);
  });
  Future<List<String>> waiting() async => [for (final w in await proofs.missing(_ws)) w.number];

  test('what is missing is listed by its day until two papers of two issuers are there', () async {
    expect(await waiting(), ['F-3', 'F-2', 'F-1', 'F-4']);
    final first = await proofs.record(_ws, 'F-1', _paper(GoodsProofKind.transport, 'Nord Fracht'));
    expect(first.ways.single.missing, [GoodsProofGap.secondPaper]);
    expect(first.ways.single.day, DateTime.utc(2026, 2, 10));
    await proofs.record(_ws, 'F-1', _paper(GoodsProofKind.transport, 'Nord Fracht'));
    final second = await proofs.record(_ws, 'F-1', _paper(GoodsProofKind.payment, 'Banque du Sud'));
    expect(second.records, hasLength(2), reason: 'the same paper sent twice is kept once');
    expect(second.ways.single.missing, isEmpty);
    // a seller in Germany needs the confirmation of arrival alone, which has no number
    await proofs.record(_ws, 'F-4', _paper(GoodsProofKind.arrivalConfirmation, 'Hafen SARL', reference: ''));
    expect(await waiting(), ['F-3', 'F-2']);
  });

  for (final (id, paper, detail) in [
    ('F-1', _paper(GoodsProofKind.arrivalConfirmation, 'Hafen'), 'kind'),
    ('F-2', _paper(GoodsProofKind.transport, 'Nord Fracht'), 'kind'),
    ('F-1', _paper(GoodsProofKind.transport, ' '), 'issuer'),
    ('F-1', _paper(GoodsProofKind.transport, 'Nord Fracht', reference: ''), 'reference'),
    ('F-1', _paper(GoodsProofKind.transport, 'Nord Fracht', on: DateTime(2026, 3, 3)), 'day'),
    ('F-3', _paper(GoodsProofKind.transport, 'Nord Fracht'), 'way'),
    ('F-5', _paper(GoodsProofKind.transport, 'Nord Fracht'), 'way'),
  ]) {
    test('${paper.kind.wire} by "${paper.issuer}" for $id is refused: $detail', () => expectLater(proofs.record(_ws, id, paper), _refused(detail)));
  }

  test('a withdrawn paper is missing again and stays readable; the invoice never changes', () async {
    final before = [...invoices];
    final kept = await proofs.record(_ws, 'F-2', _paper(GoodsProofKind.exitCertificate, 'Zoll'));
    expect(kept.ways.single.missing, isEmpty);
    final id = kept.records.single.id;
    await expectLater(proofs.withdraw(_ws, id, ' '), _refused('reason'));
    expect((await proofs.withdraw(_ws, id, 'A wrong number')).ways.single.missing, [GoodsProofGap.exitCertificate]);
    expect((await proofs.withdraw(_ws, id, 'Another word')).records.single.withdrawnReason, 'A wrong number');
    expect(invoices, [for (final i in before) same(i)]);
  });

  test('a cancelled or fully credited invoice asks for nothing and takes no paper', () async {
    invoices.add(_invoice('G-1', [('export', 'CH', 'business', '2026-01-31')], cents: -1000, creditOf: 'F-2'));
    expect(await waiting(), contains('F-2'));
    invoices.add(_invoice('G-2', [('export', 'CH', 'business', '2026-01-31')], cents: -2000, creditOf: 'F-2'));
    expect(await waiting(), ['F-3', 'F-1', 'F-4']);
    invoices.add(_invoice('F-6', [('export', 'CH', 'business', '2026-01-31')], voided: true));
    expect((await proofs.ofInvoice(_ws, 'F-6')).asks, isFalse);
    await expectLater(proofs.record(_ws, 'F-6', _paper(GoodsProofKind.exitCertificate, 'Zoll')), _refused('closed'));
  });

  test('who sees the finances reads the papers, and only who issues invoices records one', () async {
    /// The proofs as a member with [rights] meets them.
    DemoGoodsProofs as(List<String> rights) {
      final business = FakeWorkspaceRepository(
        workspaces: [
          Workspace(id: _ws, name: 'Atelier', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris', inviteCode: 'GOODCODE22',
              rolePermissions: {'member': rights}),
        ],
      )..myMember = const Member(id: 'm-2', workspaceId: _ws, userId: 'u-2', isAdmin: false, isOwner: false, status: MemberStatus.active);
      return DemoGoodsProofs(() => business, () => DateTime(2026, 3, 2, 10), () => invoices);
    }

    final refused = throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkn01));
    final reader = as(const ['viewFinances']);
    expect((await reader.ofInvoice(_ws, 'F-1')).may, isFalse);
    expect(await reader.missing(_ws), hasLength(4));
    await expectLater(reader.record(_ws, 'F-1', _paper(GoodsProofKind.transport, 'Nord Fracht')), refused);
    await expectLater(reader.withdraw(_ws, 'proof-1', 'A wrong number'), refused);
    await expectLater(as(const []).ofInvoice(_ws, 'F-1'), refused);
    final issuer = as(const ['issueInvoices']);
    expect((await issuer.ofInvoice(_ws, 'F-1')).may, isTrue);
    expect((await issuer.record(_ws, 'F-1', _paper(GoodsProofKind.transport, 'Nord Fracht'))).records, hasLength(1));
  });
}
