// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1061 / #1048 task 3.1 — the invoice data builders, in domain/ (the
// letters — statement, agreement, payments, workspace, reminder — are
// report_data_letters.dart).
//
// Every function here is a pure function of a `ReportStrings`, the
// facts it is handed and the invoice or statement it describes: no
// BuildContext, no WidgetRef, no Flutter. The gatherers that fill the
// facts from the providers are presentation/report_facts_of.dart; the
// widget boundary for the words is presentation/report_strings_l10n.dart.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:intl/intl.dart';
import 'package:meta/meta.dart';

import '../../../core/i18n/money_format.dart';
import '../../../core/i18n/rate_format.dart';
import '../../workspace/domain/payment_instructions.dart';
import '../../workspace/domain/workspace.dart';
import 'invoice_client_block.dart';
import 'invoice_due_terms.dart';
import 'invoice_issuer_country.dart';
import 'invoice_line_text.dart';
import 'invoice_national_mentions.dart';
import 'invoice_sales_tax.dart';
import 'no_vat_notes.dart';
import 'period_label.dart';
import 'report_data_tax_rules.dart';
import 'seller_address.dart';
import 'stamp_duty.dart';

export 'seller_address.dart' show siteAddressOf, siteNameOf;

/// The LEGAL mention variables (#480) shared by every document's data
/// model: the seller's statutory lines and the payment clauses. Which
/// clauses print is qualified by `qualifyClauses` (#1916) from the law
/// of the transaction and the customer's capacity: an issued invoice
/// passes its [frozen] snapshot (0349), so later settings never rewrite
/// it; a [legacy] invoice (issued before 0349) keeps the rule it was
/// printed under; anything else qualifies the live settings, with the
/// [memberCapacity] over the workspace default. [seller] (the invoice's
/// frozen party) wins over the live [workspace] for the identity
/// numbers — the snapshot is what the signature covers.
Map<String, Object?> legalMentionData(
  ReportStrings strings,
  Workspace? workspace, {
  required TaxReferenceSet reference,
  InvoiceParty? seller,
  InvoiceParty? buyer,
  String clientAddress = '',
  String clientName = '',
  /// #895 — the document is an intra-EU B2B supply: the customer owes
  /// the tax and the mention says so.
  bool reverseCharged = false,
  /// #985 — the counterparty's category when it decided (G, E).
  String counterpartyCategory = '',

  /// #2440 — BT-120 per VAT category: the distinct reasons the exempt
  /// subtotals froze, in order.
  List<String> rateExemptionReasons = const [],
  // #881 — the member's own conditions on top of the workspace's.
  PaymentTerms? memberTerms,
  /// #1916 — the invoice's legal facts as frozen at issue.
  LegalClauseSnapshot? frozen,
  /// #1916 — an issued invoice older than the snapshot.
  bool legacy = false,
  /// #1916 — the member's own stated capacity (wire), live documents.
  String? memberCapacity,
}) {
  final legal = InvoiceLegal.fromJson(workspace?.invoiceLegal ?? const {});
  final terms = PaymentTerms.ofLegal(legal).mergedWith(memberTerms);
  final sellerCountry = seller?.country ?? workspace?.countryCode ?? '';
  final clauses = frozen != null
      ? qualifyWithRules(frozen, strings, reference: reference)
      : legacy
          ? legacyClauses(legal, terms, strings)
          : qualifyWithRules(
              LegalClauseSnapshot.live(
                legal: legal,
                reference: reference,
                sellerCountry: sellerCountry,
                buyerCountry: buyer?.country ?? '',
                memberTerms: memberTerms,
                memberCapacity: memberCapacity,
              ),
              strings,
              reference: reference);
  // #871 — the bank block. A French (and German) invoice carries the
  // account it is to be paid into, and until now a designed report
  // could not print one: the details were stored but no placeholder
  // reached them, so the only way to show an IBAN was to type it into
  // the template and let it rot there when the account changed.
  final pay = PaymentInstructions.fromDb(
    workspace?.paymentInstructions ?? const {},
  );
  final identity = sellerIdentityOf(
    sellerCountry,
    vatId: seller?.vatId ?? workspace?.vatId ?? '',
    legalId: seller?.legalId ?? workspace?.legalId ?? '',
  );
  return <String, Object?>{
    'iban': pay.iban,
    'bic': pay.bic,
    'bank_name': pay.bankName,
    'bank_account': pay.accountNumber,
    'bank_code': pay.bankCode,
    // The holder is the seller; an invoice never asks to be paid to
    // anyone else, so this is not a separate field to get wrong.
    'account_holder': workspace?.name ?? '',
    'payment_reference': pay.reference,
    'seller_legal_form': frozen?.legalForm ?? legal.legalForm,
    'seller_registration': printedRegistration(sellerCountry, frozen, seller, workspace),
    // #2360/#2361 -- a Swiss UID, a Canadian business number and the Quebec
    // number print the way their country shows them (the add-on formats).
    'seller_vat_id': identity.vatId,
    'seller_legal_id': identity.legalId,
    // #878/#895/#896 — the statutory mentions: why no tax is charged and
    // when it falls due (#2478: the texts are reference data).
    ...statutoryMentionData(reference: reference, strings: strings, (
      workspace: workspace,
      seller: seller,
      buyer: buyer,
      reverseCharged: reverseCharged,
      counterpartyCategory: counterpartyCategory,
      rateExemptionReasons: rateExemptionReasons,
      frozen: frozen, flatRate: _flatRateOf(frozen, legal, legacy: legacy),
    )),
    // #886 — the client as the postal standard prints them: the full
    // name on its own line, the block (company · street · POSTAL CITY ·
    // country when abroad) beneath, the contacts beside.
    'client_name': clientName,
    'client_company': buyer?.company ?? '',
    'client_phone': buyer?.phone ?? '',
    'client_email': buyer?.email ?? '',
    'client_address': clientAddress,
    // #482 — the client's own identifiers on B2B documents.
    'client_vat_id': buyer?.vatId ?? '',
    'client_legal_id': buyer?.legalId ?? '',
    'client_member_number': buyer?.memberNumber ?? '',
    // #881 — whether anything printed is the member's own condition.
    'payment_terms_source': frozen?.termsSource ??
        PaymentTerms.sourceOf(memberTerms),
    // #1916 — qualified per transaction, never by the reader's language.
    'payment_terms': clauses.paymentTerms.text,
    'late_penalty': clauses.latePenalty.text,
    'recovery_indemnity': clauses.recoveryIndemnity.text,
    'escompte': clauses.escompte.text,
    'insurance': frozen?.insurance ?? legal.insurance,
    'special_mentions': frozen?.specialMentions ?? legal.specialMentions,
  };
}

/// The flat-rate regime a document names: the one it froze, none for an issued invoice that froze nothing ([legacy]), and
/// what the business answers [today] while nothing is issued, because the invoice will freeze that.
String _flatRateOf(LegalClauseSnapshot? frozen, InvoiceLegal today, {required bool legacy}) =>
    frozen?.flatRateRegime ?? (legacy ? '' : today.flatRateRegime);

/// [legalMentionData] of a letter that is no invoice: its statutory notes name the law in force on the day [on] it is
/// dated; without a day, the last confirmed one.
Map<String, Object?> letterMentionData(
  ReportStrings strings,
  Workspace? workspace, {
  required TaxReferenceSet reference,
  required DateTime? on,
  PaymentTerms? memberTerms,
}) => {
  ...legalMentionData(strings, workspace, reference: reference, memberTerms: memberTerms),
  ...statutoryMentionData((workspace: workspace, seller: null, buyer: null, reverseCharged: false, counterpartyCategory: '',
    flatRate: InvoiceLegal.fromJson(workspace?.invoiceLegal ?? const {}).flatRateRegime, rateExemptionReasons: const [], frozen: null), reference: reference, asOf: on == null ? null : isoDay(on), strings: strings),
};

/// [legalMentionData] of an invoice: its frozen parties and clauses, and the
/// statutory texts in force on the day it was issued (#2478), so a text
/// changed later never reaches a document issued before. A credit note has
/// those of the invoice it credits ([notesDayOf]).
Map<String, Object?> _invoiceLegalMentionData(
  ReportStrings strings,
  Invoice invoice,
  Workspace? workspace, {
  required TaxReferenceSet reference,
  PaymentTerms? memberTerms,
  String? memberCapacity,
}) {
  final rateReasons = {
    for (final t in invoice.vatTotals)
      if (t.exemptionReason.isNotEmpty) t.exemptionReason,
  }.toList();
  // #5291 -- the country the invoice was issued from, never the business's current one; a party that stored
  // none prints as it always did.
  final issuer = invoiceIssuerCountry(invoice, businessCountry: workspace?.countryCode ?? '');
  final stored = storedIssuerCountry(invoice);
  final seller = stored.isEmpty ? invoice.sellerParty : invoice.sellerParty?.copyWith(country: stored);
  final statutory = statutoryMentionData(reference: reference, (
    workspace: workspace,
    seller: seller,
    buyer: invoice.buyerParty,
    reverseCharged: invoice.isReverseCharged,
    counterpartyCategory: invoice.counterpartyCategory,
    rateExemptionReasons: rateReasons,
    frozen: invoice.legalClauses,
    flatRate: _flatRateOf(invoice.legalClauses, InvoiceLegal.fromJson(workspace?.invoiceLegal ?? const {}), legacy: isLegacyInvoice(invoice)),
  ), lines: isLegacyInvoice(invoice) ? const [] : invoice.lines, asOf: notesDayOf(invoice), strings: strings, sold: suppliesOutsideUnion(invoice));
  // The stamp duty is due because no VAT is: it is said under the reason.
  final stamp = stampDutyMention(invoice);
  return {
    ...legalMentionData(
      strings,
      workspace,
      reference: reference,
      seller: seller,
      buyer: invoice.buyerParty,
      clientAddress: clientAddressOf(invoice, issuer, strings),
      clientName: clientNameOf(invoice),
      reverseCharged: invoice.isReverseCharged,
      counterpartyCategory: invoice.counterpartyCategory,
      rateExemptionReasons: rateReasons,
      memberTerms: memberTerms,
      frozen: invoice.legalClauses,
      legacy: isLegacyInvoice(invoice),
      memberCapacity: memberCapacity,
    ),
    ...statutory,
    ...invoiceTaxRuleData(strings, invoice),
    if (stamp != null)
      'exemption_reason': [statutory['exemption_reason'], stamp]
          .whereType<String>()
          .where((t) => t.isNotEmpty)
          .join('\n'),
  };
}

String _rateText(ReportStrings strings, double percent) =>
    ratePercentText(percent, locale: strings.formatLocale);

/// One position of the invoice as the placeholders of a design read it.
Map<String, Object?> _lineData(ReportStrings strings, Invoice invoice,
    InvoiceLine line, MoneyFormat currency,
    {required bool association}) {
  // #2362 -- a sales-tax line quotes its net price; its tax is stated below.
  final quoted = invoice.quotedCents(line);
  // #4436 -- the track IDs frozen on a goods line; a line that took nothing traced carries neither key
  final tracks = invoice.lineTracks[line.commercialLineId] ?? const <LineTrack>[];
  return {
    ...lineTrackFields(tracks),
    'label': invoiceLineText(strings, line,
        association: association, period: invoice.period),
    // #1002 — what the line IS, its percentage and its month, so a design
    // composes its own wording for the recurring position.
    'kind': line.kind,
    'pct': line.kind == 'subscription' ? line.label : '',
    'month': monthNameOf(strings.localeName, invoice.period),
    'amount': currency.formatMinor(quoted),
    'negative': line.amountCents < 0,
    // #480 — quantity, unit price and per-line VAT so a template can print
    // the statutory line detail.
    // #4162 -- a commercial line states its exact quantity, unit and price.
    'qty': lineQuantityText(strings, line),
    'unit_price': lineUnitPriceText(line, currency) ??
        currency.formatMinor(
            line.quantity > 1 ? quoted ~/ line.quantity : quoted),
    'vat_rate': line.vatPercent > 0 && !invoice.isSalesTax
        ? _rateText(strings, line.vatPercent)
        : '',
    // #4162 -- a commercial line's net is the one the server froze.
    'net': currency.formatMinor(invoice.isSalesTax
        ? quoted
        : line.authoritativeNetCents),
  };
}

/// The field `deposit_invoice`, on an invoice that asks for a deposit only: every other document keeps its data as it was,
/// and the field reads there as no.
Map<String, Object?> _depositMark(Invoice invoice) => invoice.isDepositInvoice ? const {'deposit_invoice': true} : const {};

/// The report data model (#470/#474) — every value the Liquid bands
/// can reference, resolved where formatting is at hand. Amounts arrive
/// pre-formatted in the workspace currency; the flags feed
/// `{% if %}` conditions. Shared by the PDF render AND the in-app
/// quick preview. [workspace] feeds the legal mention variables (#480);
/// null leaves the seller lines empty and the clauses on their
/// localized statutory defaults.
Map<String, Object?> invoiceReportData(
  ReportStrings strings,
  Invoice invoice, {
  required TaxReferenceSet reference,
  required bool proforma,
  required bool copy,
  Workspace? workspace,
  PaymentTerms? memberTerms,
  /// #910 — the day the settlement is due. A French invoice must carry
  /// it (art. L441-9 code de commerce), and until now the document said
  /// only "à 30 jours" in prose while the app showed a date computed
  /// from the reminder delay: two deadlines, neither of them stated on
  /// the paper. Null leaves the placeholder empty.
  DateTime? dueAt,
  /// #1916 — the member's stated capacity, for an unissued document.
  String? memberCapacity,
}) {
  final currency = documentMoneyFormat(invoice.currency, locale: strings.formatLocale);
  final dateFormat = DateFormat.yMMMd(strings.documentDateLocale);
  // #870 — an association's positions are participations, not
  // subscriptions; the same word everywhere the document is produced.
  final association = invoice.sellerIsAssociationOr(
    InvoiceLegal.fromJson(workspace?.invoiceLegal ?? const {}).isAssociation,
  );
  final legalData = _invoiceLegalMentionData(strings, invoice, workspace,
      reference: reference,
      memberTerms: memberTerms, memberCapacity: memberCapacity);
  // #2356 — what the seller's own law adds (IT stamp duty, ES correcting
  // invoice, FR category of the operation), after the owner's mentions.
  final national = nationalMentionsOf(
    invoice,
    reference,
    workspaceCountry: workspace?.countryCode ?? '',
    workspaceVatRegime: workspace?.vatRegime ?? 'not_subject',
    workspaceVatId: workspace?.vatId ?? '',
    workspaceLegalId: workspace?.legalId ?? '',
  );
  return <String, Object?>{
    'workspace': invoice.workspaceName,
    'workspace_address': invoiceSellerAddress(strings, invoice, workspace),
    // #946 — the site the document concerns, when it is not the default
    // one, and the other sites the month's attendance stood at.
    'site_name': siteNameOf(invoice),
    'site_address': siteAddressOf(invoice),
    'usage_sites': usageSitesOf(invoice),
    'member': invoice.clientName,
    'number': invoice.number,
    'period': invoicePeriodText(strings, invoice, dateFormat),
    // #1002 — the month's name and the year on their own, for a designed
    // label such as « {{ period_month }} 100 % ».
    'period_month': monthNameOf(strings.localeName, invoice.period),
    'period_year': invoice.period?.split('-').first ?? '',
    'issued': dateFormat.format(invoice.issuedAt),
    // #910 — the settlement date, on the document itself.
    'due_date': dueAt == null || invoice.number.isEmpty
        ? ''
        : dateFormat.format(dueAt),
    // #922 — what Chorus Pro reads from the XML, said on the paper too.
    'purchase_order': invoice.buyerParty?.orderReference ?? '',
    'buyer_reference': invoice.buyerParty?.reference ?? '',
    'issued_by': '', // a stated name only: InvoicePrintPeople.data
    'replaces': invoice.replacesNumber,
    ...documentTotalData(invoice.currency, currency, invoice.totalCents),
    'charges': currency.formatMinor(invoice.chargesCents),
    'payments': currency.formatMinor(
      invoice.lines
          .where((l) => l.amountCents < 0)
          .fold(0, (sum, l) => sum + l.amountCents),
    ),
    // #480 — total HT / total TVA beside the TTC the bands always had.
    'net_total': currency.formatMinor(invoice.netCents),
    'vat_total': currency.formatMinor(invoice.vatCents),
    'voided': invoice.isVoided,
    'proforma': proforma, 'invoice_reference': _invoiceReferenceOf(invoice, workspace, proforma: proforma),
    'copy': copy,
    // #508 — a negative document is a credit note the workspace pays.
    'credit_note': invoice.isCreditNote, ..._depositMark(invoice),
    'refund_total': currency.formatMinor(-invoice.totalCents),
    'has_vat': invoice.vatTotals.any((t) => t.vatCents > 0),
    'lines': [
      for (final line in invoice.lines)
        _lineData(strings, invoice, line, currency, association: association),
    ],
    'vat': [
      for (final t in invoice.vatTotals.where((t) => t.vatCents > 0))
        // #2361 — a Canadian total states its GST / HST / QST apart, each on
        // its own base: GST 5 % 50.00, QST 9,975 % 99.75.
        if (t.components.isEmpty)
          {
            'rate': _rateText(strings, t.percent),
            'net': currency.formatMinor(t.netCents),
            'amount': currency.formatMinor(t.vatCents),
          }
        else
          for (final c in t.components)
            {
              // #2362 -- a sales tax goes by the jurisdiction that levies it.
              'rate': '${c.name.isNotEmpty ? c.name : taxSchemeName(c.scheme, strings.localeName ?? '')} '
                  '${_rateText(strings, c.percent)}',
              'net': currency.formatMinor(c.baseCents),
              'amount': currency.formatMinor(c.taxCents),
            },
    ],
    ...withDueTerms(strings, legalData, invoice, dueAt), // #5220
    ...invoiceMentionsBesideLegal('${legalData['special_mentions'] ?? ''}', creditReasonLine(strings, invoice), national),
  };
}

/// #5209 — the invoice's own reference, frozen at issue: what the payer
/// quotes and the bank match reads, when the business has an account to be
/// paid into (`payment_reference` stays the workspace's hint, the same on
/// every invoice): the frozen QR reference for a QR-IBAN, else the creditor
/// reference ([invoicePayerReference]). None on a proforma.
String _invoiceReferenceOf(Invoice invoice, Workspace? workspace, {required bool proforma}) {
  if (proforma) return '';
  final pay = PaymentInstructions.fromDb(workspace?.paymentInstructions ?? const {});
  final qr = pay.qrIban.trim().isNotEmpty;
  if (!qr && pay.iban.trim().isEmpty && pay.accountNumber.trim().isEmpty) return '';
  return invoicePayerReference(
    toQrIban: qr,
    invoiceNumber: invoice.number,
    creditNote: invoice.isCreditNote,
    legalSnapshot: invoice.legalSnapshot,
  );
}

/// #1916 — an ISSUED invoice that carries no legal snapshot: issued
/// before 0349, its evidence is unknown and it renders as it always did.
/// An unnumbered document (a preview) is not legacy: it qualifies live.
bool isLegacyInvoice(Invoice invoice) =>
    invoice.legalSnapshot == null && invoice.number.isNotEmpty;

/// #946 — the other sites the month's attendance stood at.
String usageSitesOf(Invoice invoice) {
  final home = invoice.sellerParty?.site ?? '';
  return invoice.attendance
      .map((a) => a.site)
      .where((s) => s.isNotEmpty && s != home)
      .toSet()
      .join(', ');
}

// #2478 (C2 of #2476) -- the two statutory lines of a document: WHY no tax is
// charged (BT-120) and WHEN it falls due. The texts are reference data
// (`exemption_text` rows); [asOf] is the day of the document.
/// What decides the mentions: the live workspace, overridden by the frozen
/// parties and snapshot of an issued document. `flatRate` is the flat-rate regime the document names ([_flatRateOf]).
@visibleForTesting
typedef StatutoryMentionInput = ({
  Workspace? workspace,
  InvoiceParty? seller,
  InvoiceParty? buyer,
  bool reverseCharged,
  String counterpartyCategory,
  List<String> rateExemptionReasons,
  LegalClauseSnapshot? frozen,
  String flatRate,
});

/// `vat_exigibility_mention` and `exemption_reason` of a document. Its
/// [lines] decide whether the first speaks of services alone: where an issued
/// invoice froze a day of its own for goods, and on a preview where the
/// invoice would freeze one on [asOf]. A document without [lines] has one
/// sentence for everything. [strings] are the words of the document's language,
/// and [sold] is what a customer outside the Union buys.
Map<String, Object?> statutoryMentionData(
  StatutoryMentionInput c, {
  Iterable<InvoiceLine> lines = const [],
  required TaxReferenceSet reference,
  String? asOf,
  ReportStrings strings = const ReportStrings(),
  InvoiceSupplies sold = InvoiceSupplies.services,
}) {
  final country = c.seller?.country ?? c.workspace?.countryCode ?? '';
  final regime = vatRegimeFromWire(
      c.seller?.vatRegime ?? c.workspace?.vatRegime ?? 'not_subject');
  final legal = InvoiceLegal.fromJson(c.workspace?.invoiceLegal ?? const {});
  // #895 — a reverse-charged supply states WHY no tax is charged, and that
  // mention is statutory: it wins over the seller's own text.
  final buyerReason = c.buyer?.taxExemptionReason.trim() ?? '';
  final own = (c.seller?.taxExemptionReason ?? c.workspace?.taxExemptionReason ?? '').trim();
  final reason = c.reverseCharged
      ? printedReverseChargeNote(strings, country, asOf: asOf, reference: reference)
      : c.counterpartyCategory == 'G'
          ? printedOutsideUnionNote(strings, country, sold: sold, asOf: asOf, reference: reference)
          : c.counterpartyCategory == 'E' && buyerReason.isNotEmpty
              ? buyerReason
              // #2440 — BT-120 per VAT category: each exempt subtotal
              // states its own rate's reason, once.
              : c.rateExemptionReasons.isNotEmpty
                  ? c.rateExemptionReasons.join('\n')
                  : own.isNotEmpty
                      ? own
                      : defaultExemptionMention(
                          country,
                          regime,
                          vatId: c.seller?.vatId ?? c.workspace?.vatId ?? '',
                          flatRate: c.flatRate,
                          asOf: asOf,
                          reference: reference,
                        );
  final onReceipts = c.frozen?.onPaymentBasis ?? taxPointBasisOf(legal, country, reference: reference).onReceipts;
  // The rule of the goods is not confirmed yet, so a reference without a day answers with the one before it. The day is
  // handed to this question alone: the choice of the seller above is read as it always was.
  final goods = c.frozen?.goodsExigibility ??
      goodsExigibilityOf(onReceipts ? 'payment' : 'invoice', country, asOf: asOf, reference: reference);
  return {
    // #896 — WHEN the tax falls due, said on the document.
    'vat_exigibility_mention': exigibilityMention(
      regime: regime,
      sellerCountry: country,
      onPaymentBasis: onReceipts,
      apart: goods == goodsAtDelivery ? lines : const [],
      asOf: asOf,
      reference: reference,
    ),
    'exemption_reason': reason,
  };
}
