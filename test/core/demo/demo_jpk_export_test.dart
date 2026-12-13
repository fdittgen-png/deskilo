// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2379 — Demo's real approved foreign-currency bill reaches the existing
// posting engine; a Polish JPK attempt refuses rather than inventing PLN or
// statutory facts. This is a refusal scenario, not a filing simulation.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Demo posted bill refuses a Polish export without Polish facts',
    () async {
      // #4819 -- the reference business is single-currency: the foreign bill is Zurich's licence, billed in euros
      final demo = DemoFixture.build();
      final zurich = demo.stores.at(DemoSpaceKey.zurich);
      await zurich.buying.purchases.decideBill(
        demoZurichSpaceId,
        'ch-bill-abroad',
        1,
        approve: true,
        reason: '',
        requestId: 'demo-jpk',
      );
      final profile = (await zurich.books.fetchBookProfiles(demoZurichSpaceId)).first;
      final set = await zurich.books.fetchPostings(
        demoZurichSpaceId,
        profile.issuerSiteId,
        demo.seededAt.subtract(const Duration(days: 60)),
        demo.seededAt,
      );
      final bill = set.postings.singleWhere(
        (p) => p.documentId == 'ch-bill-abroad' && p.kind == PostingKind.supplierBill,
      );
      final result = buildSafTFinancial(
        SafTFinancialRequest(
          profile: SafTFinancialProfile.poland,
          period: FiscalYear.calendar(demo.seededAt.year),
          opening: const [],
          postings: [bill],
          accountNames: const {'606': 'Expenses', '401': 'Suppliers'},
          accountTypes: const {},
          parties: const {},
          partyDetails: const {},
          company: const InvoiceParty(),
          contact: const SafTContact(firstName: '', lastName: ''),
          currency: profile.functionalCurrency,
          softwareVersion: 'demo',
          createdAt: demo.seededAt,
          reference: const TaxReferenceSet([]),
        ),
      );
      expect(result, isA<SafTFinancialRefused>());
      final codes = (result as SafTFinancialRefused).gaps.map(
        (gap) => gap.polish?.code,
      );
      expect(codes, contains(JpkKrPdGapCode.currencyNotPln));
      expect(codes, contains(JpkKrPdGapCode.sectionReconciliation));
    },
  );
}
