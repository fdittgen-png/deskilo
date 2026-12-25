// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4566 -- a Demo invoice is written in the language its business had when it
// was issued, as the server freezes it (0753): Kessler Conseil, a French
// business, issues an invoice; its business then writes its documents in
// German; the invoice still reads in French (fr_FR), and a credit note issued
// after the change is a new document, written in German (de_FR), whose
// structured note says so in German.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/e_invoice_identity.dart';
import 'package:deskilo/features/money/presentation/invoice_document_locale.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../../helpers/document_words.dart';

const _ws = demoFreelancerSpaceId;

void main() {
  test(
    'an issued invoice keeps the language it was issued in; a credit note '
    'issued after the business changes language is written in the new one',
    () async {
      // Bruno, who owns the business, issues: his business is listed as his
      final fixture = DemoFixture.build()..becomePersona(DemoPersona.member);
      final space = fixture.space(DemoSpaceKey.freelancer);
      final commands = space.money.standaloneInvoiceCommands;
      final members = await space.workspaces.fetchMembers(_ws);
      final customer = members.firstWhere((m) => !m.isOwner).id;
      final saved = await commands.saveDraft(
        workspaceId: _ws,
        draft: StandaloneDraft(
          subjectMemberId: customer,
          serviceDate: fixture.seededAt,
          dueOn: fixture.seededAt.add(const Duration(days: 30)),
          lines: const [
            StandaloneLine(
              description: 'Consulting',
              quantity: '1.5',
              unitCode: 'hour',
              unitLabel: 'h',
              unEceCode: 'HUR',
              unitPrice: '80',
            ),
          ],
        ),
      );
      final issued = await commands.issue(
        workspaceId: _ws,
        draftId: saved.draftId,
        revision: saved.revision,
        requestId: 'lang-4566',
      );
      Invoice read(String id) =>
          space.money.invoices.firstWhere((i) => i.id == id);
      final invoice = read(issued.invoiceId);
      expect([invoice.documentLanguage, invoice.formatLocale], ['fr', 'fr_FR']);

      // the business now writes its documents in German
      final at = space.workspaces.workspaces.indexWhere((w) => w.id == _ws);
      final Workspace business = space.workspaces.workspaces[at].copyWith(
        defaultLocale: 'de',
      );
      space.workspaces.workspaces[at] = business;

      final kept = read(invoice.id);
      expect([kept.documentLanguage, kept.formatLocale], ['fr', 'fr_FR']);
      expect(
        invoiceDocumentLocaleOf(
          kept,
          country: business.countryCode,
          locale: business.defaultLocale,
          reference: ActiveTaxReference.current,
        ).language,
        'fr',
        reason: 'the invoice reads in the language it was issued in',
      );

      final line = creditableLines(kept, [kept]).single;
      final credited = await commands.issueCreditNote(
        workspaceId: _ws,
        invoiceId: kept.id,
        requestId: 'lang-4566-credit',
        lines: [(lineId: line.lineId, quantity: '0.5')],
      );
      final credit = read(credited.invoiceId);
      expect([credit.documentLanguage, credit.formatLocale], ['de', 'de_FR']);
      final words = documentWords(
        invoiceDocumentLocaleOf(
          credit,
          country: business.countryCode,
          locale: business.defaultLocale,
          reference: ActiveTaxReference.current,
        ),
      );
      final cii = XmlDocument.parse(
        buildInvoiceCii(
          EInvoiceInput(
            paymentReferenceRules: installedPaymentReferenceRules,
            nationalRules: installedNationalInvoiceRules,
            invoice: credit,
            seller: sellerOf(credit, business),
            buyer: buyerOf(credit, business),
            lineText: (l) => l.label,
            reference: ActiveTaxReference.current,
            preceding: PrecedingInvoice.of(kept),
            creditedLineNote: words.creditedLine,
          ),
        ),
      );
      final note = cii
          .findAllElements('Content', namespace: '*')
          .first
          .innerText;
      expect(note, words.creditedLine(1, kept.number));
      expect(
        note,
        isNot(
          documentWords((language: 'fr', formatLocale: 'fr_FR'))
              .creditedLine(1, kept.number),
        ),
      );
    },
  );
}
