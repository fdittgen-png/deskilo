// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5121 -- one invoice followed through every channel it leaves by, after
// the business changed what it writes in. The Demo's Pézenas business issues
// an invoice in French; it then writes its documents in German from a new
// address. The invoice keeps its language, number, amounts and the address it
// was issued from; a partial credit note issued after the change is a new
// document in German that names the invoice it credits; the e-mail of each is
// written in its own document's language; a reminder of the invoice is a
// letter of today, in the invoice's language, asking for what the credit left
// and leaving the invoice itself as it was; and the structured exports of
// both carry the same codes and amounts whatever language their words are in.
import 'package:deskilo/core/demo/data/money/demo_invoice_mail.dart';
import 'package:deskilo/core/demo/data/money/demo_outbox.dart';
import 'package:deskilo/core/demo/data/money/demo_reminder_mail.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/invoice_mail_commands.dart';
import 'package:deskilo/features/money/application/reminder_mail_commands.dart';
import 'package:deskilo/features/money/domain/invoice_balance.dart';
import 'package:deskilo/features/money/domain/invoice_mail.dart';
import 'package:deskilo/features/money/domain/report_data_letters.dart';
import 'package:deskilo/features/money/domain/report_facts.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/e_invoice_identity.dart';
import 'package:deskilo/features/money/presentation/invoice_document_locale.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:xml/xml.dart';

import '../../helpers/document_words.dart';

const _ws = demoFirstSpaceId;

/// A customer of the business with an e-mail address on file.
const _customer = 'member-4';

final _fr = lookupAppLocalizations(const Locale('fr'));
final _de = lookupAppLocalizations(const Locale('de'));

/// The structured invoice of [invoice] with its words in [words]' language.
String _cii(
  Invoice invoice,
  Workspace business,
  ReportStrings words, {
  Invoice? preceding,
}) => buildInvoiceCii(
  EInvoiceInput(
    paymentReferenceRules: installedPaymentReferenceRules,
    nationalRules: installedNationalInvoiceRules,
    invoice: invoice,
    seller: sellerOf(invoice, business),
    buyer: buyerOf(invoice, business),
    lineText: (l) => l.label,
    reference: ActiveTaxReference.current,
    preceding: preceding == null ? null : PrecedingInvoice.of(preceding),
    creditedLineNote: words.creditedLine,
  ),
);

/// [xml] without its free-text notes: what a machine reads of it.
String _withoutNotes(String xml) {
  final doc = XmlDocument.parse(xml);
  for (final note in doc.findAllElements('Content', namespace: '*').toList()) {
    note.children.clear();
  }
  return doc.toXmlString();
}

String _text(XmlDocument doc, String name) =>
    doc.findAllElements(name, namespace: '*').first.innerText;

void main() {
  setUpAll(initializeDateFormatting);

  test('one invoice through credit, e-mail, reminder and export, after the '
      'business changed its language and address', () async {
    final fixture = DemoFixture.build();
    final space = fixture.space(DemoSpaceKey.home);
    final commands = space.money.standaloneInvoiceCommands;
    Invoice read(String id) =>
        space.money.invoices.firstWhere((i) => i.id == id);

    // ── issued in French ────────────────────────────────────────────────
    final saved = await commands.saveDraft(
      workspaceId: _ws,
      draft: StandaloneDraft(
        subjectMemberId: _customer,
        serviceDate: fixture.seededAt,
        dueOn: fixture.seededAt.add(const Duration(days: 30)),
        lines: const [
          StandaloneLine(
            description: 'Conseil',
            quantity: '2',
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
      requestId: 'journey-5121',
    );
    final original = read(issued.invoiceId);
    expect([original.documentLanguage, original.formatLocale], ['fr', 'fr_FR']);
    final issuedFrom = original.workspaceAddress;
    expect(issuedFrom, isNotEmpty);

    // ── the business then writes in German, from a new address ──────────
    final at = space.workspaces.workspaces.indexWhere((w) => w.id == _ws);
    final Workspace business = space.workspaces.workspaces[at].copyWith(
      defaultLocale: 'de',
      address: '9 rue Neuve\n34120 Pézenas',
      street: '9 rue Neuve',
    );
    space.workspaces.workspaces[at] = business;

    final invoice = read(original.id);
    expect(invoice.number, original.number);
    expect(invoice.totalCents, original.totalCents);
    expect(invoice.workspaceAddress, issuedFrom);
    final invoiceLocale = invoiceDocumentLocaleOf(
      invoice,
      country: business.countryCode,
      locale: business.defaultLocale,
      reference: ActiveTaxReference.current,
    );
    expect(invoiceLocale, (language: 'fr', formatLocale: 'fr_FR'));

    // ── a partial credit: a new document, in German, naming the invoice ──
    final line = creditableLines(invoice, [invoice]).single;
    final credited = await commands.issueCreditNote(
      workspaceId: _ws,
      invoiceId: invoice.id,
      requestId: 'journey-5121-credit',
      lines: [(lineId: line.lineId, quantity: '0.5')],
    );
    final credit = read(credited.invoiceId);
    expect([credit.documentLanguage, credit.formatLocale], ['de', 'de_FR']);
    expect(credit.creditOfInvoiceId, invoice.id);
    expect(credit.number, isNot(invoice.number));
    expect(credit.totalCents, -invoice.totalCents ~/ 4);
    expect(read(invoice.id).number, original.number);
    final creditLocale = invoiceDocumentLocaleOf(
      credit,
      country: business.countryCode,
      locale: business.defaultLocale,
      reference: ActiveTaxReference.current,
    );
    final creditXml = XmlDocument.parse(
      _cii(
        credit,
        business,
        documentWords(creditLocale),
        preceding: invoice,
      ),
    );
    expect(_text(creditXml, 'TypeCode'), '381');
    expect(
      creditXml
          .findAllElements('InvoiceReferencedDocument', namespace: '*')
          .single
          .findAllElements('IssuerAssignedID', namespace: '*')
          .single
          .innerText,
      invoice.number,
      reason: 'the correction names the invoice it corrects',
    );

    // ── the e-mail of each, in its own document's language ───────────────
    final outbox = DemoOutbox.of(fixture);
    final mail = InvoiceMailCommands(DemoInvoiceMail(outbox));
    final balance = invoiceBalanceOf(invoice, null, all: space.money.invoices);
    expect(balance.remainingCents, invoice.totalCents + credit.totalCents);
    final frMoney = moneyFormat(invoice.currency, locale: 'fr');
    final invoiceLetter = mail.letter(
      l10n: lookupAppLocalizations(Locale(invoiceLocale.language)),
      document: (
        title: '',
        language: invoiceLocale.language,
        pdfBase64: '',
        fileName: '${invoice.number}.pdf',
      ),
      number: invoice.number,
      amounts: (
        currency: invoice.currency,
        totalCents: invoice.totalCents,
        credit: false,
        owedCents: balance.remainingCents,
        dueOn: null,
      ),
    );
    expect(invoiceLetter.subject, _fr.billInvoiceCard(invoice.number));
    expect(
      invoiceLetter.text,
      _fr.invoiceEmailTextOwed(
        invoice.number,
        frMoney.formatMinor(balance.remainingCents),
      ),
    );
    final creditLetter = mail.letter(
      l10n: lookupAppLocalizations(Locale(creditLocale.language)),
      document: (
        title: '',
        language: creditLocale.language,
        pdfBase64: '',
        fileName: '${credit.number}.pdf',
      ),
      number: credit.number,
      amounts: (
        currency: credit.currency,
        totalCents: credit.totalCents,
        credit: true,
        owedCents: 0,
        dueOn: null,
      ),
    );
    expect(creditLetter.subject, _de.billCreditNoteCard(credit.number));
    expect(
      creditLetter.text,
      _de.invoiceEmailTextCredit(
        credit.number,
        moneyFormat(
          credit.currency,
          locale: 'de',
        ).formatMinor(-credit.totalCents),
      ),
    );
    for (final (document, letter) in [
      (invoice, invoiceLetter),
      (credit, creditLetter),
    ]) {
      final answer = await mail.send(
        workspaceId: _ws,
        invoiceId: document.id,
        kind: InvoiceMailKind.first,
        attemptId: 'journey-5121-mail-${document.id}',
        letter: letter,
      );
      expect(answer, isA<InvoiceMailAnswered>(), reason: document.number);
    }

    // ── a reminder: today's letter, in the invoice's language ────────────
    final words = documentWords(invoiceLocale);
    final data = reminderReportData(
      words,
      ReminderFacts(
        now: fixture.seededAt.add(const Duration(days: 45)),
        workspace: business,
        balance: balance,
      ),
      invoice,
      level: 1,
      reference: ActiveTaxReference.current,
    );
    expect(data['number'], invoice.number);
    expect(data['workspace_address'], issuedFrom);
    expect(
      data['remaining_to_pay'],
      documentMoneyFormat(
        invoice.currency,
        locale: invoiceLocale.formatLocale,
      ).formatMinor(balance.remainingCents),
    );
    final reminders = ReminderMailCommands(DemoReminderMail(outbox));
    final reminderLetter = reminders.letter(
      l10n: _fr,
      document: (
        title: _fr.reminderPdfTitleFriendly,
        language: invoiceLocale.language,
        pdfBase64: '',
        fileName: 'rappel-${invoice.number}.pdf',
      ),
      number: invoice.number,
      currency: invoice.currency,
      owedCents: balance.remainingCents,
    );
    final reminded = await reminders.send(
      workspaceId: _ws,
      invoiceId: invoice.id,
      level: 1,
      attemptId: 'journey-5121-reminder',
      letter: reminderLetter,
    );
    expect(reminded, isA<ReminderMailAnswered>());
    expect(
      [
        for (final r in outbox.sent)
          if (r.invoiceId == invoice.id || r.invoiceId == credit.id)
            (r.kind, r.subject, r.language),
      ],
      [
        (DemoMailKind.invoice, _fr.billInvoiceCard(invoice.number), 'fr'),
        (DemoMailKind.invoice, _de.billCreditNoteCard(credit.number), 'de'),
        (
          DemoMailKind.reminder,
          '${_fr.reminderPdfTitleFriendly} ${invoice.number}',
          'fr',
        ),
      ],
    );
    final after = read(invoice.id);
    expect(
      [
        after.number,
        after.documentLanguage,
        after.formatLocale,
        after.totalCents,
        after.workspaceAddress,
        after.lines.map((l) => (l.label, l.amountCents)).toList(),
      ],
      [
        original.number,
        original.documentLanguage,
        original.formatLocale,
        original.totalCents,
        original.workspaceAddress,
        original.lines.map((l) => (l.label, l.amountCents)).toList(),
      ],
      reason: 'the reminder leaves the invoice it reminds of as it was',
    );

    // ── the exports: the same codes and amounts in any language ──────────
    final deWords = documentWords((language: 'de', formatLocale: 'de_FR'));
    final frWords = documentWords((language: 'fr', formatLocale: 'fr_FR'));
    expect(
      _cii(invoice, business, frWords),
      _cii(invoice, business, deWords),
      reason: 'an invoice\'s structured part holds no word of the reader',
    );
    final creditFr = _cii(credit, business, frWords, preceding: invoice);
    final creditDe = _cii(credit, business, deWords, preceding: invoice);
    expect(creditFr, isNot(creditDe), reason: 'the note is in words');
    expect(_withoutNotes(creditFr), _withoutNotes(creditDe));
    final invoiceXml = XmlDocument.parse(_cii(invoice, business, frWords));
    expect(_text(invoiceXml, 'TypeCode'), '380');
    expect(_text(invoiceXml, 'GrandTotalAmount'), '192.00');
    expect(_text(creditXml, 'GrandTotalAmount'), '48.00');
  });
}
