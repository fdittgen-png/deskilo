// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:xml/xml.dart';

import 'commercial_deposit.dart';
import 'e_invoice_totals.dart';
import 'einvoice_format.dart';
import 'einvoice_input.dart';
import 'goods_free_of_vat.dart';
import 'invoice.dart';
import 'invoice_line_commercial.dart';
import 'invoice_structured_line.dart';
import 'line_track.dart';
import 'payment_means.dart';
import 'subdivision.dart';
import 'swiss_qr_bill.dart';
import 'vat_rate.dart';
import 'vat_regime.dart';
// #2354 — the 27 member states live once, in vat_compliance.dart; the
// e-invoice affordance shows only for workspaces established in one.

/// EN 16931 e-invoice as UBL 2.1 XML (the EU norm's primary syntax,
/// Directive 2014/55/EU), CustomizationID `urn:cen.eu:en16931:2017`.
///
/// Mapping of the app's SOLDE model onto the norm:
///  * positive positions (subscription, overage, supplements, services,
///    packages, charge adjustments) → `InvoiceLine`s;
///  * confirmed payments/credits → `LegalMonetaryTotal/PrepaidAmount`
///    (BT-113), NOT negative lines — the norm's own place for amounts
///    already received;
///  * the invoice total (solde) → `PayableAmount` (BT-115).
///
/// Tax coding follows the seller's declared [VatRegime] (0069) and the
/// invoice's own VAT breakdown (0072), because the norm's fatal rules
/// differ per category:
///  * `O` — outside the scope of VAT: no rate, no seller tax identifier
///    (BR-O-02/BR-O-05), reason code `VATEX-EU-O` (BR-O-10);
///  * `E` — exempt: rate 0, seller VAT identifier and an exemption reason
///    required (BR-E-02/BR-E-05/BR-E-10);
///  * `S` — taxed: one `TaxSubtotal` per rate, each with its percentage
///    (BR-S-05), and the seller's VAT identifier (BR-S-02).
///
/// Because DesKilo's prices are VAT-INCLUSIVE, every amount the norm wants
/// tax-exclusive (BT-131 line net, BT-109 total net) is the EXTRACTED net
/// from [vatSplit]; BT-112 stays the gross the member actually pays, so
/// BR-CO-15 (net + tax = gross) holds by construction.
///
/// Element order follows the UBL 2.1 XSD sequence — a schema-invalid
/// document is rejected before any business rule is even evaluated.
/// Everything renders from the invoice's own SNAPSHOT (`seller`/`buyer`);
/// [lineText] supplies the localized position wording like the PDF.
String buildInvoiceUbl(
  EInvoiceInput input, {
  /// #2358 — the profile the document claims. Every element a profile
  /// adds is emitted for that profile only: the bare EN 16931 file stays
  /// byte-identical to what was always downloaded.
  UblProfile profile = UblProfile.en16931,
}) {
  final writer = _UblWriter(input, profile);
  // #1919 — a credit note carrying payments has no truthful UBL form, and
  // the readiness check refuses it before export (EInvoiceGap.creditNoteWithPayments).
  if (writer.creditNote && writer.totals.moneyCents != 0) {
    throw ArgumentError(
        'a credit note that nets payments has no EN 16931 credit-note form');
  }
  _refuseQrIbanWithoutReference(input);
  refuseCreditNoteWithoutPreceding(input);
  refuseDeductionWithoutDeposit(input);
  return writer.write();
}

/// #2380 — a QR-IBAN account with no frozen QR reference cannot be stated:
/// the account refuses a payment without one, and the derived one is
/// ambiguous. The readiness check refuses it before export
/// (EInvoiceGap.qrIbanWithoutReference); a direct call fails loudly.
void _refuseQrIbanWithoutReference(EInvoiceInput input) {
  if (qrIbanWithoutReference(
    account: input.iban,
    creditNote: input.invoice.isCreditNote,
    legalSnapshot: input.invoice.legalSnapshot,
    rules: input.paymentReferenceRules,
  )) {
    throw ArgumentError('a QR-IBAN payment needs the QR reference frozen at issue');
  }
}

/// The UBL document, one method per section of it.
class _UblWriter {
  _UblWriter(this.input, this.profile)
      : totals = eInvoiceTotalsOf(
          invoice: input.invoice,
          seller: input.seller,
          buyer: input.buyer,
          reference: input.reference,
          rules: input.nationalRules,
        ),
        // #1919 — a negative document is a CREDIT NOTE: its own root, type
        // code and lines, every amount stated as what is credited
        // (positive), so a charge netted on it is a negative line.
        creditNote = input.invoice.isCreditNote;

  final EInvoiceInput input;
  final UblProfile profile;
  final EInvoiceTotals totals;
  final bool creditNote;
  final XmlBuilder builder = XmlBuilder();

  Invoice get invoice => input.invoice;
  bool get profiled => profile != UblProfile.en16931;
  int get sign => creditNote ? -1 : 1;
  String get docName => creditNote ? 'CreditNote' : 'Invoice';

  void cbc(String name, String text, [Map<String, String> attrs = const {}]) {
    builder.element('cbc:$name', nest: () {
      attrs.forEach(builder.attribute);
      builder.text(text);
    });
  }

  /// #1077 — the currency's own grain, not the euro's.
  void money(String name, int cents) => cbc(
      name, minorToText(cents, invoice.currency), {'currencyID': invoice.currency});

  String write() {
    builder.processing('xml', 'version="1.0" encoding="UTF-8"');
    builder.element(docName, nest: () {
      builder
        ..namespace('urn:oasis:names:specification:ubl:schema:xsd:$docName-2')
        ..namespace(
            'urn:oasis:names:specification:ubl:schema:xsd:'
            'CommonBasicComponents-2',
            'cbc')
        ..namespace(
            'urn:oasis:names:specification:ubl:schema:xsd:'
            'CommonAggregateComponents-2',
            'cac');
      header();
      references();
      party('AccountingSupplierParty', input.seller, isSeller: true);
      party('AccountingCustomerParty', input.buyer, isSeller: false);
      taxRepresentative();
      ublDelivery(builder, input.invoice);
      payment();
      taxTotal();
      monetaryTotal();
      for (final (i, line) in totals.supplies.indexed) {
        invoiceLine(i, line);
      }
    });
    return builder.buildDocument().toXmlString(pretty: true, indent: '  ');
  }

  /// Identification, dates, type and currency.
  void header() {
    cbc('CustomizationID', profile.customizationId);
    if (profile.profileId.isNotEmpty) cbc('ProfileID', profile.profileId);
    cbc('ID', invoice.number);
    cbc('IssueDate', invoice.issuedAt.toIso8601String().split('T').first);
    // BT-9 — the schema places it right after the issue date, on an
    // invoice only (a credit note states no due date there).
    final dueDate = input.dueDate;
    if (profiled && !creditNote && dueDate != null) {
      cbc('DueDate', dueDate.toIso8601String().split('T').first);
    }
    cbc(creditNote ? 'CreditNoteTypeCode' : 'InvoiceTypeCode',
        invoiceTypeCodeOf(invoice, knowsDeposit: profile.knowsDepositInvoice));
    // BT-7 -- the VAT of a deposit arises on the day its money came in, stated where that is not the day of the invoice
    if (invoice.depositReceivedOn case final day?) cbc('TaxPointDate', day.toIso8601String().split('T').first);
    cbc('DocumentCurrencyCode', invoice.currency);
  }

  /// The buyer reference, the period, the order and the replaced invoice.
  void references() {
    final buyer = input.buyer;
    // #922 — BT-10, the buyer reference (Chorus Pro: code service). The
    // schema orders it here, after the currency and before the period.
    if (buyer.reference.isNotEmpty) cbc('BuyerReference', buyer.reference);
    // BT-73/74 — the invoiced month as the norm states a period, not as
    // free-text prose in a note.
    final period = _periodDates(invoice.period);
    if (period != null) {
      builder.element('cac:InvoicePeriod', nest: () {
        cbc('StartDate', period.start);
        cbc('EndDate', period.end);
      });
    }
    // #922 — BT-13, the purchase-order reference (Chorus Pro: numéro
    // d'engagement). After the period, before any billing reference.
    // #4736 — BT-14, the seller's sales order, is its SalesOrderID; UBL
    // wants an ID beside it, 'NA' when the buyer named no order
    // (PEPPOL-EN16931-R001's convention).
    final salesOrder = input.seller.orderReference;
    if (buyer.orderReference.isNotEmpty || salesOrder.isNotEmpty) {
      builder.element('cac:OrderReference', nest: () {
        cbc('ID', buyer.orderReference.isNotEmpty ? buyer.orderReference : 'NA');
        if (salesOrder.isNotEmpty) cbc('SalesOrderID', salesOrder);
      });
    }
    billingReference();
  }

  /// BG-3 -- the invoice a credit note credits, with its date (#4558); a
  /// replacement names the invoice it replaces, and a final invoice every
  /// deposit invoice it takes off.
  void billingReference() {
    final preceding = input.preceding;
    final number = preceding?.number ?? invoice.replacesNumber;
    if (number.isNotEmpty) referencedInvoice(number, preceding?.issuedAt);
    for (final deposit in input.deposits) {
      referencedInvoice(deposit.number, deposit.issuedAt);
    }
  }

  /// One earlier invoice by its number (BT-25) and, where known, its date (BT-26).
  void referencedInvoice(String number, DateTime? issuedAt) {
    builder.element('cac:BillingReference', nest: () {
      builder.element('cac:InvoiceDocumentReference', nest: () {
        cbc('ID', number);
        if (issuedAt != null) {
          cbc('IssueDate', issuedAt.toIso8601String().split('T').first);
        }
      });
    });
  }

  void party(String aggregate, InvoiceParty p, {required bool isSeller}) {
    builder.element('cac:$aggregate', nest: () {
      builder.element('cac:Party', nest: () {
        // BT-34 / BT-49 — the electronic address comes first in the
        // party; Peppol and XRechnung route by it.
        if (profiled && p.endpointId.isNotEmpty) {
          cbc('EndpointID', p.endpointId,
              {if (p.endpointScheme.isNotEmpty) 'schemeID': p.endpointScheme});
        }
        partyAddress(p);
        partyTaxScheme(p, isSeller: isSeller);
        builder.element('cac:PartyLegalEntity', nest: () {
          cbc('RegistrationName', p.name);
          // BT-30 — with BT-31 absent this is what satisfies BR-CO-26.
          if (p.legalId.isNotEmpty) cbc('CompanyID', p.legalId);
        });
        if (isSeller) partyContact(p);
      });
    });
  }

  void partyAddress(InvoiceParty p) {
    builder.element('cac:PostalAddress', nest: () {
      if (p.street.isNotEmpty) {
        cbc('StreetName', p.street.replaceAll('\n', ', '));
      }
      if (p.city.isNotEmpty) cbc('CityName', p.city);
      if (p.postalCode.isNotEmpty) cbc('PostalZone', p.postalCode);
      // BT-39 / BT-54 — CIUS-RO requires the county.
      // #3649 -- CIUS-RO wants the whole ISO 3166-2 code (`RO-B`).
      final region = subdivisionIso(p.country, p.subdivision);
      if (profiled && region.isNotEmpty) cbc('CountrySubentity', region);
      builder.element('cac:Country', nest: () {
        cbc('IdentificationCode', p.country.toUpperCase());
      });
    });
  }

  /// BT-31 / BT-48. A category-O seller must NOT carry one (BR-O-02) —
  /// its identifier is the legal registration.
  void partyTaxScheme(InvoiceParty p, {required bool isSeller}) {
    final showVat =
        p.vatId.isNotEmpty && (!isSeller || !totals.regime.forbidsVatId);
    if (showVat) taxScheme(p.vatId, 'VAT');
    // BT-32 — in UBL the same group under a scheme that is not `VAT`; `FC` is
    // the code list's word for a tax registration, the one CII writes too.
    final registration = isSeller ? sellerTaxRegistrationOf(p) : '';
    if (registration.isNotEmpty) taxScheme(registration, 'FC');
  }

  /// One tax identifier of a party and the scheme it belongs to.
  void taxScheme(String id, String scheme) {
    builder.element('cac:PartyTaxScheme', nest: () {
      cbc('CompanyID', id);
      builder.element('cac:TaxScheme', nest: () {
        cbc('ID', scheme);
      });
    });
  }

  /// BG-11 — the seller's tax representative, after both parties in UBL's order.
  /// A seller outside the scope of VAT names none (BR-O-02).
  void taxRepresentative() {
    final representative = input.seller.taxRepresentative;
    if (representative == null || totals.regime.forbidsVatId) return;
    builder.element('cac:TaxRepresentativeParty', nest: () {
      builder.element('cac:PartyName', nest: () => cbc('Name', representative.name));
      builder.element('cac:PostalAddress', nest: () {
        builder.element('cac:Country', nest: () {
          cbc('IdentificationCode', representative.country.toUpperCase());
        });
      });
      taxScheme(representative.vatId, 'VAT');
    });
  }

  /// BG-6 — the seller's contact; XRechnung makes all three mandatory
  /// (BR-DE-2/5/6/7).
  void partyContact(InvoiceParty p) {
    if (!profiled || (p.email.isEmpty && p.phone.isEmpty)) return;
    builder.element('cac:Contact', nest: () {
      final name = p.person.isNotEmpty ? p.person : invoice.issuerName;
      if (name.isNotEmpty) cbc('Name', name);
      if (p.phone.isNotEmpty) cbc('Telephone', p.phone);
      if (p.email.isNotEmpty) cbc('ElectronicMail', p.email);
    });
  }

  /// BT-81/83/84 — how to pay, where and with which reference for a transfer, and on what terms.
  void payment() {
    if (paymentMeansOf(input, profile: profile) case final means?) {
      builder.element('cac:PaymentMeans', nest: () {
        cbc('PaymentMeansCode', means.code);
        if (means == PaymentMeans.creditTransfer) payeeAccount();
      });
    }
    if (profiled && input.paymentTerms.isNotEmpty) {
      builder.element('cac:PaymentTerms', nest: () {
        cbc('Note', input.paymentTerms);
      });
    }
  }

  /// BT-83 and BT-84 — the reference the payer quotes with a transfer, and the account it goes to.
  void payeeAccount() {
    final iban = input.iban;
    final reference = paymentReferenceFor(
      account: iban,
      invoiceNumber: invoice.number,
      creditNote: creditNote,
      legalSnapshot: invoice.legalSnapshot,
      rules: input.paymentReferenceRules,
    );
    if (reference.isNotEmpty) cbc('PaymentID', reference);
    builder.element('cac:PayeeFinancialAccount', nest: () {
      cbc('ID', iban.replaceAll(' ', ''));
    });
  }

  int get netCents =>
      sign * totals.supplyBreakdown.fold<int>(0, (sum, t) => sum + t.netCents);
  int get taxCents =>
      sign * totals.supplyBreakdown.fold<int>(0, (sum, t) => sum + t.vatCents);

  void taxTotal() {
    builder.element('cac:TaxTotal', nest: () {
      money('TaxAmount', taxCents);
      // One subtotal per rate (BR-CO-18): the breakdown is per rate, not
      // per line, and its sum is the tax above.
      for (final total in totals.supplyBreakdown) {
        taxSubtotal(total);
      }
    });
  }

  void taxSubtotal(InvoiceVatTotal total) {
    builder.element('cac:TaxSubtotal', nest: () {
      money('TaxableAmount', sign * total.netCents);
      money('TaxAmount', sign * total.vatCents);
      builder.element('cac:TaxCategory', nest: () {
        cbc('ID', total.category);
        // BR-S-05 wants the real rate; BR-E-05 the 0 spelled out;
        // BR-O-05 forbids a rate at all.
        if (total.category != 'O') cbc('Percent', percentText(total.percent));
        if (total.category != 'S') {
          if (totals.exemptionCodeOf(total) case final code when code.isNotEmpty) {
            cbc('TaxExemptionReasonCode', code);
          }
          // #2440 — BT-120 per category: the rate's own reason first.
          final reason = total.exemptionReason.isNotEmpty
              ? total.exemptionReason
              : totals.exemptionText;
          if (reason.isNotEmpty) {
            cbc('TaxExemptionReason', reason);
          }
        }
        builder.element('cac:TaxScheme', nest: () {
          cbc('ID', 'VAT');
        });
      });
    });
  }

  void monetaryTotal() {
    builder.element('cac:LegalMonetaryTotal', nest: () {
      // BR-CO-10/13: the sum of the line nets IS the tax-exclusive total.
      money('LineExtensionAmount', netCents);
      money('TaxExclusiveAmount', netCents);
      // BR-CO-15 — net plus tax; a rated reversal reduces both.
      money('TaxInclusiveAmount', netCents + taxCents);
      // BT-113 — money already received; never a reversed supply (#1919).
      if (!creditNote && totals.moneyCents > 0) {
        money('PrepaidAmount', totals.moneyCents);
      }
      money('PayableAmount', sign * invoice.totalCents);
    });
  }

  /// #4162 -- BT-127: the line of the preceding invoice a credit-note line credits.
  void lineNote(StructuredCommercialLine? exact) {
    if (creditedLineNoteOf(input, exact) case final note?) cbc('Note', note);
  }

  void invoiceLine(int index, InvoiceLine line) {
    // The norm's line amount is tax-EXCLUSIVE (BT-131), so the gross
    // price is split exactly as the breakdown above splits it. #1919 —
    // signed as the document states it: a reversal on an invoice and a
    // charge on a credit note are negative lines.
    // #4162 — a commercial line states its exact facts (null on a legacy one).
    final exact = structuredCommercialLine(
      line,
      creditNote: creditNote,
      currency: invoice.currency,
    );
    final lineNet = exact?.netCents ??
        sign * vatSplit(line.amountCents, line.vatPercent).netCents;
    // #1091 — keep quantity × unit price arithmetically consistent on
    // the amount actually EMITTED (the NET, not the gross: 4 × €10.00 at
    // 20% → net 8.33 must not ship 2.08 × 4 = 8.32).
    // BR-27 — the item price is never negative: a negative line is a
    // negative QUANTITY at a positive price.
    final (:quantity, :unitCents) = legacyStatedQuantity(line.quantity, lineNet);
    // #2356 — the category the server froze on the line wins (a Z
    // zero-rated line of a VAT-registered seller); an older line derives it.
    final lineCategory = line.vatCategory.isNotEmpty
        ? line.vatCategory
        : line.vatPercent > 0 ? 'S' : totals.category;
    builder.element('cac:${docName}Line', nest: () {
      cbc('ID', '${index + 1}');
      lineNote(exact);
      cbc(creditNote ? 'CreditedQuantity' : 'InvoicedQuantity',
          exact?.quantity ?? '$quantity',
          {'unitCode': exact?.unitCode ?? pieceUnitCode});
      money('LineExtensionAmount', lineNet);
      builder.element('cac:Item', nest: () {
        cbc('Name', input.lineText(line));
        builder.element('cac:ClassifiedTaxCategory', nest: () {
          cbc('ID', lineCategory);
          if (lineCategory != 'O') cbc('Percent', percentText(line.vatPercent));
          builder.element('cac:TaxScheme', nest: () {
            cbc('ID', 'VAT');
          });
        });
        // #4436 -- BG-32: the lot and the pieces a goods line took, as item attributes (BT-160, BT-161)
        for (final t in invoice.lineTracks[line.commercialLineId] ?? const <LineTrack>[]) {
          builder.element('cac:AdditionalItemProperty', nest: () {
            cbc('Name', t.kind == LineTrackKind.lot ? 'Lot' : 'Serial number');
            cbc('Value', t.code);
          });
        }
      });
      builder.element('cac:Price', nest: () {
        if (exact == null) {
          money('PriceAmount', unitCents);
        } else {
          cbc('PriceAmount', exact.unitPrice, {'currencyID': invoice.currency});
          if (exact.baseQuantity != null) {
            cbc('BaseQuantity', exact.baseQuantity!,
                {'unitCode': exact.baseUnitCode});
          }
        }
      });
    });
  }
}


/// 'yyyy-MM' → the month's first and last calendar day.
({String start, String end})? _periodDates(String? period) {
  if (period == null) return null;
  final parts = period.split('-');
  if (parts.length < 2) return null;
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  if (year == null || month == null) return null;
  final last = DateTime(year, month + 1, 0);
  final ym = yearMonth(year, month);
  return (
    start: '$ym-01',
    end: '$ym-${twoDigits(last.day)}',
  );
}
