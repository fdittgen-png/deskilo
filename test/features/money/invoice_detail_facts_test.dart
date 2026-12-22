// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2494 — the detail sheet's decisions, as a table: who the document is
// billed to, the client beside the period, the issuer's notes and which
// trail sections apply.
import 'package:deskilo/features/money/application/invoice_detail_facts.dart';
import 'package:deskilo/features/money/domain/billing_rules.dart';
import 'package:deskilo/features/money/domain/invoice_tax_rules.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/frozen_tax_rules.dart';
import '../../helpers/test_clock.dart';

Invoice _invoice({
  String memberName = 'Flo',
  String memberAddress = '1 rue A\n\n34120 Pézenas',
  InvoiceKind kind = InvoiceKind.full,
  String? maturityBasis,
  String? settledBy,
  List<SettledSource> settles = const [],
}) => Invoice(
  id: 'inv-1',
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: 'INV-1',
  issuedAt: kTestNow,
  period: kTestPeriod,
  title: kTestPeriod,
  lines: const [],
  totalCents: 25000,
  currency: 'EUR',
  memberName: memberName,
  memberAddress: memberAddress,
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: 'Owner',
  signature: 'sig',
  kind: kind,
  maturityBasis: maturityBasis,
  settledByInvoiceId: settledBy,
  settles: settles,
);

InvoiceMatch _match(String status) => InvoiceMatch(
  invoiceId: 'inv-1',
  paidCents: 25000,
  resolution: 'exact',
  status: status,
  matchedAt: kTestNow,
);

/// The sentences naming [taxRules], its days written as in the snapshot.
List<String> _taxRules(Object? taxRules, {String? creditOf}) => taxRuleLinesOf(
  const ReportStrings(),
  taxRuledInvoice(taxRules, creditOf: creditOf),
  day: (day) => day.toIso8601String().substring(0, 10),
);

/// A French gate, and [rows] read on the tax point.
Map<String, Object?> _french(Object? rows, {String on = '2026-11-30'}) => {
  'gate': {'on': '2026-12-04', 'rule': taxRuleRow('FR', 'gate', '2026-09-01')},
  'components': {'on': on, 'rules': rows},
};

const _gate = 'Invoicing rules for FR, version from 2026-09-01, read on 2026-12-04';
const _twenty = 'Rate 20% for FR, version from 2014-01-01, read on 2026-11-30';

void main() {
  group('the tax rules a document froze', () {
    test('a gate and two components give three sentences', () {
      final rows = [
        taxRuleRow('FR', '20', '2014-01-01', percent: 20),
        taxRuleRow('FR', '5.5', '2014-01-01', percent: 5.5),
      ];
      expect(_taxRules(_french(rows)), [
        _gate,
        _twenty,
        'Rate 5.5% for FR, version from 2014-01-01, read on 2026-11-30',
      ]);
    });

    test('a credit note has no gate, and its day is that of the corrected invoice', () {
      expect(_taxRules(creditTaxRules, creditOf: 'invoice-1'), [
        'Rate 14.975% for CA, version from 2026-03-01, read on 2026-07-31, the tax point of the corrected invoice',
      ]);
    });

    test('a version that has ended since is named the same way', () {
      final ended = taxRuleRow('FR', '20', '2014-01-01', percent: 20, to: '2026-12-31');
      expect(_taxRules(_french([ended])), [_gate, _twenty]);
    });

    test('a rule in its first version claims no day the law began', () {
      expect(_taxRules(invoiceTaxRules).first, 'Invoicing rules for CA, first version, read on 2026-08-04');
    });

    test('no key, or nothing readable under it, gives none', () {
      for (final odd in <Object?>[null, 'x', 7, const <Object?>[], const <Object?, Object?>{}, const {'gate': 'x', 'components': 3}]) {
        expect(_taxRules(odd), isEmpty, reason: '$odd');
      }
      expect(taxRulesOf(null), isEmpty);
    });

    test('a null rule or an unknown field leaves the rest readable', () {
      expect(_taxRules({..._french(null), 'gate': {'on': '2026-12-04', 'rule': null}}), isEmpty);
      expect(_taxRules(_french('x')), [_gate]);
      expect(_taxRules(_french([taxRuleRow('FR', '20', '2014-01-01', percent: 20)], on: '2026-02-30')), [_gate]);
      expect(
        _taxRules(_french([
          null,
          'x',
          taxRuleRow('FR', 'no rate', '2014-01-01'),
          taxRuleRow(' ', 'no country', '2014-01-01', percent: 5),
          taxRuleRow('FR', 'no day', 'soon', percent: 5),
          {...taxRuleRow('fr', '20', '2014-01-01'), 'percent': '20', 'unknown': true},
        ])),
        [_gate, _twenty],
      );
    });
  });

  test('billed to: the client and the address lines, empty parts dropped', () {
    expect(
      InvoiceDetailFacts.of(
        _invoice(),
        null,
        canIssue: false,
        showMemberName: false,
      ).billedTo,
      'Flo, 1 rue A, 34120 Pézenas',
    );
    expect(
      InvoiceDetailFacts.of(
        _invoice(memberName: ''),
        null,
        canIssue: false,
        showMemberName: true,
      ).billedTo,
      '1 rue A, 34120 Pézenas',
    );
  });

  final cases =
      <
        ({
          String name,
          Invoice invoice,
          InvoiceMatch? match,
          bool canIssue,
          bool showMemberName,
          String? hold,
          String? client,
          bool kindRow,
          String? held,
          bool maturity,
          bool trail,
          bool folded,
          bool standing,
        })
      >[
        (
          name: 'a plain invoice, read by its member',
          invoice: _invoice(),
          match: null,
          canIssue: false,
          showMemberName: false,
          hold: 'dispute',
          client: null,
          kindRow: false,
          held: null,
          maturity: false,
          trail: false,
          folded: false,
          standing: false,
        ),
        (
          name: 'the issuer sees the hold and a maturity to review',
          invoice: _invoice(maturityBasis: 'member_term'),
          match: _match('confirmed'),
          canIssue: true,
          showMemberName: true,
          hold: 'dispute',
          client: 'Flo',
          kindRow: false,
          held: 'dispute',
          maturity: true,
          trail: false,
          folded: false,
          standing: true,
        ),
        (
          name:
              'the document term needs no review; a pending match is not '
              'standing',
          invoice: _invoice(maturityBasis: 'document_term'),
          match: _match('pending'),
          canIssue: true,
          showMemberName: true,
          hold: null,
          client: 'Flo',
          kindRow: false,
          held: null,
          maturity: false,
          trail: false,
          folded: false,
          standing: false,
        ),
        (
          name: 'a settlement names what it carries',
          invoice: _invoice(
            kind: InvoiceKind.settlement,
            settles: const [
              SettledSource(invoiceId: 'a', number: 'A', totalCents: 100),
            ],
          ),
          match: null,
          canIssue: true,
          showMemberName: false,
          hold: null,
          client: null,
          kindRow: true,
          held: null,
          maturity: false,
          trail: true,
          folded: false,
          standing: false,
        ),
        (
          name: 'a settled invoice names its settlement',
          invoice: _invoice(settledBy: 'set-1'),
          match: null,
          canIssue: false,
          showMemberName: false,
          hold: null,
          client: null,
          kindRow: false,
          held: null,
          maturity: false,
          trail: false,
          folded: true,
          standing: false,
        ),
      ];
  for (final c in cases) {
    test(c.name, () {
      final facts = InvoiceDetailFacts.of(
        c.invoice,
        c.match,
        canIssue: c.canIssue,
        showMemberName: c.showMemberName,
        heldReason: c.hold,
      );
      expect(facts.client, c.client);
      expect(facts.showKindRow, c.kindRow);
      expect(facts.heldReason, c.held);
      expect(facts.showMaturityReview, c.maturity);
      expect(facts.showSettlementTrail, c.trail);
      expect(facts.showFolded, c.folded);
      expect(facts.standingMatch != null, c.standing);
    });
  }
}
