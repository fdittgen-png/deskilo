// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:xml/xml.dart';

import 'commercial_deposit.dart';
import 'e_invoice_totals.dart';
import 'einvoice_input.dart';
import 'invoice.dart';
import 'invoice_line_commercial.dart';
import 'invoice_structured_line.dart';
import 'line_track.dart';
import 'payment_means.dart';
import 'subdivision.dart';
import 'swiss_qr_bill.dart';
import 'vat_rate.dart';
import 'vat_regime.dart';
/// EN 16931 as UN/CEFACT **CII** (Cross Industry Invoice, D16B) — the
/// syntax Factur-X embeds inside the PDF. Same semantics as the UBL
/// builder, different grammar: France, Germany and every hybrid workflow
/// exchange CII, so a coworking that sends one PDF sends this.
///
/// Profile: `urn:cen.eu:en16931:2017` (Factur-X EN 16931 / COMFORT) — the
/// app's positions carry enough for the full norm profile, so there is no
/// reason to downgrade to BASIC.
///
/// Tax follows the invoice's own breakdown (0072): one
/// `ApplicableTradeTax` per rate in the settlement group, and the
/// tax-exclusive amounts are the nets EXTRACTED from the VAT-inclusive
/// prices ([vatSplit]) — the same arithmetic the server signed.
///
/// Element ORDER is the whole game in CII: every group is an XSD sequence,
/// and a document out of order is rejected before a single business rule is
/// read. The order below follows the norm's own mapping table.
String buildInvoiceCii(EInvoiceInput input) {
  _refuseQrIbanWithoutReference(input);
  refuseCreditNoteWithoutPreceding(input);
  refuseDeductionWithoutDeposit(input);
  return _CiiWriter(input).write();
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


/// The CII document, one method per section of it.
class _CiiWriter {
  _CiiWriter(this.input)
      : totals = eInvoiceTotalsOf(
          invoice: input.invoice,
          seller: input.seller,
          buyer: input.buyer,
          reference: input.reference,
          rules: input.nationalRules,
        );

  final EInvoiceInput input;
  final EInvoiceTotals totals;
  final XmlBuilder builder = XmlBuilder();

  Invoice get invoice => input.invoice;

  /// #4162 -- a credit note (381) states its lines and amounts as what it
  /// credits, positive, like the UBL CreditNote (#1919); EN 16931 wants at
  /// least one line (BR-16). One that nets money received is refused before
  /// it is sent (readiness) and keeps the charges-and-prepaid statement.
  bool get statesCredit => invoice.isCreditNote && totals.moneyCents == 0;
  int get sign => statesCredit ? -1 : 1;
  InvoiceParty get seller => input.seller;
  InvoiceParty get buyer => input.buyer;

  void ram(String name, String text, [Map<String, String> attrs = const {}]) {
    builder.element('ram:$name', nest: () {
      attrs.forEach(builder.attribute);
      builder.text(text);
    });
  }

  /// #1077 — the currency's own grain, not the euro's.
  void money(String name, int cents, [Map<String, String> attrs = const {}]) =>
      ram(name, minorToText(cents, invoice.currency), attrs);

  void date(String name, DateTime value) {
    builder.element('ram:$name', nest: () {
      builder.element('udt:DateTimeString', nest: () {
        // CII dates are `format="102"` — YYYYMMDD, no separators.
        builder
          ..attribute('format', '102')
          ..text(ymd(value));
      });
    });
  }

  String write() {
    builder.processing('xml', 'version="1.0" encoding="UTF-8"');
    builder.element('rsm:CrossIndustryInvoice', nest: () {
      builder
        ..namespace(
            'urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100',
            'rsm')
        ..namespace(
            'urn:un:unece:uncefact:data:standard:'
            'ReusableAggregateBusinessInformationEntity:100',
            'ram')
        ..namespace(
            'urn:un:unece:uncefact:data:standard:UnqualifiedDataType:100',
            'udt');
      context();
      document();
      builder.element('rsm:SupplyChainTradeTransaction', nest: () {
        for (final (i, line)
            in (statesCredit ? totals.supplies : totals.charges).indexed) {
          tradeLine(i, line);
        }
        agreement();
        // Mandatory even when empty: services have no delivery event.
        builder.element('ram:ApplicableHeaderTradeDelivery', nest: () {});
        settlement();
      });
    });
    return builder.buildDocument().toXmlString(pretty: true, indent: '  ');
  }

  /// Which guideline this document claims to follow.
  void context() {
    builder.element('rsm:ExchangedDocumentContext', nest: () {
      builder.element('ram:GuidelineSpecifiedDocumentContextParameter',
          nest: () {
        ram('ID', 'urn:cen.eu:en16931:2017');
      });
    });
  }

  /// The document itself: number, type, date and the legal notes.
  void document() {
    builder.element('rsm:ExchangedDocument', nest: () {
      ram('ID', invoice.number);
      ram('TypeCode', invoiceTypeCodeOf(invoice, knowsDeposit: true));
      date('IssueDateTime', invoice.issuedAt);
      legalNotes();
    });
  }

  /// #2358 — BT-22 with the French CIUS subject codes (BR-FR-05): the
  /// recovery indemnity (PMT), the late-payment penalties (PMD) and the
  /// early-payment discount (AAB), as frozen with the invoice.
  void legalNotes() {
    final clauses = invoice.legalClauses?.clauses;
    if (clauses == null || !input.nationalRules.writesNationalCiusNotes(seller.country)) return;
    for (final (code, text) in [
      ('PMT', clauses.recoveryIndemnity),
      ('PMD', clauses.latePenalty),
      ('AAB', clauses.escompte),
    ]) {
      if (text.trim().isEmpty) continue;
      builder.element('ram:IncludedNote', nest: () {
        ram('Content', text.trim());
        ram('SubjectCode', code);
      });
    }
  }

  /// #4162 -- BT-127: the line of the preceding invoice a credit-note line credits.
  void lineNote(StructuredCommercialLine? exact) {
    if (creditedLineNoteOf(input, exact) case final note?) {
      builder.element('ram:IncludedNote', nest: () => ram('Content', note));
    }
  }

  void tradeLine(int index, InvoiceLine line) {
    // #4162 — a commercial line states its exact facts (null on a legacy one).
    final exact = structuredCommercialLine(
      line,
      creditNote: invoice.isCreditNote,
      currency: invoice.currency,
    );
    // BT-131/BT-146 are tax-exclusive: split the gross like the
    // breakdown does.
    final lineNet = exact?.netCents ??
        sign * vatSplit(line.amountCents, line.vatPercent).netCents;
    // #1091 — divisibility is tested on the NET, which is what the
    // unit price is emitted from. See invoice_ubl.dart.
    // A charge netted on a credit note is a negative quantity at a positive
    // price, as in the UBL (BR-27).
    final (:quantity, :unitCents) = legacyStatedQuantity(line.quantity, lineNet);
    // #2356 — the category the server froze on the line wins (a Z
    // zero-rated line of a VAT-registered seller); an older line derives it.
    final lineCategory = line.vatCategory.isNotEmpty
        ? line.vatCategory
        : line.vatPercent > 0 ? 'S' : totals.category;
    builder.element('ram:IncludedSupplyChainTradeLineItem', nest: () {
      builder
        ..element('ram:AssociatedDocumentLineDocument', nest: () {
          ram('LineID', '${index + 1}');
          lineNote(exact);
        })
        ..element('ram:SpecifiedTradeProduct', nest: () {
          ram('Name', input.lineText(line));
          // #4436 -- BG-32: the lot and the pieces a goods line took, as item attributes (BT-160, BT-161)
          for (final t in invoice.lineTracks[line.commercialLineId] ?? const <LineTrack>[]) {
            builder.element('ram:ApplicableProductCharacteristic', nest: () {
              ram('Description', t.kind == LineTrackKind.lot ? 'Lot' : 'Serial number');
              ram('Value', t.code);
            });
          }
        });
      builder.element('ram:SpecifiedLineTradeAgreement', nest: () {
        builder.element('ram:NetPriceProductTradePrice', nest: () {
          if (exact == null) {
            money('ChargeAmount', unitCents);
          } else {
            ram('ChargeAmount', exact.unitPrice);
            if (exact.baseQuantity != null) {
              ram('BasisQuantity', exact.baseQuantity!,
                  {'unitCode': exact.baseUnitCode});
            }
          }
        });
      });
      builder.element('ram:SpecifiedLineTradeDelivery', nest: () {
        ram('BilledQuantity', exact?.quantity ?? '$quantity',
            {'unitCode': exact?.unitCode ?? pieceUnitCode});
      });
      builder.element('ram:SpecifiedLineTradeSettlement', nest: () {
        builder
          ..element('ram:ApplicableTradeTax', nest: () {
            ram('TypeCode', 'VAT');
            ram('CategoryCode', lineCategory);
            // BR-S-05 wants the real rate, BR-E-05 the zero spelled
            // out; BR-O-05 forbids any rate at all.
            if (lineCategory != 'O') {
              ram('RateApplicablePercent', percentText(line.vatPercent));
            }
          })
          ..element('ram:SpecifiedTradeSettlementLineMonetarySummation',
              nest: () {
            money('LineTotalAmount', lineNet);
          });
      });
    });
  }

  /// Who trades with whom, and the references the buyer asked for.
  void agreement() {
    builder.element('ram:ApplicableHeaderTradeAgreement', nest: () {
      // #922 — BT-10 leads the agreement in CII's element order.
      if (buyer.reference.isNotEmpty) ram('BuyerReference', buyer.reference);
      party('SellerTradeParty', seller, isSeller: true);
      party('BuyerTradeParty', buyer, isSeller: false);
      taxRepresentative();
      // #4736 — BT-14, the seller's sales order, precedes the buyer's
      // purchase order in CII's element order.
      if (seller.orderReference.isNotEmpty) {
        builder.element('ram:SellerOrderReferencedDocument', nest: () {
          ram('IssuerAssignedID', seller.orderReference);
        });
      }
      // #922 — BT-13 follows the parties.
      if (buyer.orderReference.isNotEmpty) {
        builder.element('ram:BuyerOrderReferencedDocument', nest: () {
          ram('IssuerAssignedID', buyer.orderReference);
        });
      }
    });
  }

  void party(String element, InvoiceParty p, {required bool isSeller}) {
    builder.element('ram:$element', nest: () {
      ram('Name', p.name);
      partyLegalId(p);
      partyAddress(p);
      // #2358 — BT-34 / BT-49: the electronic address a platform
      // routes by (BR-FR-12/13 make both mandatory in France).
      if (p.endpointId.isNotEmpty) {
        builder.element('ram:URIUniversalCommunication', nest: () {
          ram('URIID', p.endpointId,
              {if (p.endpointScheme.isNotEmpty) 'schemeID': p.endpointScheme});
        });
      }
      final showVat =
          p.vatId.isNotEmpty && (!isSeller || !totals.regime.forbidsVatId);
      if (showVat) vatNumber(p.vatId);
      // BT-32 — the registration number of an exempt seller without a VAT number.
      final registration = isSeller ? sellerTaxRegistrationOf(p) : '';
      if (registration.isNotEmpty) taxRegistration(registration, 'FC');
    });
  }

  /// The VAT number of a party.
  void vatNumber(String id) => taxRegistration(id, 'VA');

  /// One tax identifier of a party: `VA` a VAT number, `FC` a tax registration.
  void taxRegistration(String id, String scheme) {
    builder.element('ram:SpecifiedTaxRegistration', nest: () {
      ram('ID', id, {'schemeID': scheme});
    });
  }

  /// BG-11 — the seller's tax representative, after both parties in CII's order.
  /// A seller outside the scope of VAT names none (BR-O-02).
  void taxRepresentative() {
    final representative = seller.taxRepresentative;
    if (representative == null || totals.regime.forbidsVatId) return;
    builder.element('ram:SellerTaxRepresentativeTradeParty', nest: () {
      ram('Name', representative.name);
      builder.element('ram:PostalTradeAddress', nest: () {
        ram('CountryID', representative.country.toUpperCase());
      });
      vatNumber(representative.vatId);
    });
  }

  /// BT-30 — the identifier a category-O seller is allowed to carry
  /// (BR-O-02 forbids the tax registration). #941 — BT-30 / BT-47: the
  /// legal registration of EITHER party, with the scheme a reader needs to
  /// interpret it — SIREN (ICD 0002) or SIRET (ICD 0009).
  void partyLegalId(InvoiceParty p) {
    if (p.legalId.isEmpty) return;
    builder.element('ram:SpecifiedLegalOrganization', nest: () {
      final scheme = input.nationalRules.legalIdSchemeOf(p.country, p.legalId);
      ram('ID', p.legalId.replaceAll(' ', ''),
          scheme.isEmpty ? const {} : {'schemeID': scheme});
    });
  }

  void partyAddress(InvoiceParty p) {
    builder.element('ram:PostalTradeAddress', nest: () {
      // Postcode FIRST — the CII sequence is not the human order.
      if (p.postalCode.isNotEmpty) ram('PostcodeCode', p.postalCode);
      if (p.street.isNotEmpty) {
        ram('LineOne', p.street.replaceAll('\n', ', '));
      }
      if (p.city.isNotEmpty) ram('CityName', p.city);
      ram('CountryID', p.country.toUpperCase());
      // #2358 — BT-39 / BT-54, after the country in CII's sequence.
      // #3649 -- the region's code, read through the one mapping.
      final region = subdivisionPart(p.country, p.subdivision);
      if (region.isNotEmpty) ram('CountrySubDivisionName', region);
    });
  }

  /// Currency, payment means, tax groups, period, terms, totals.
  void settlement() {
    builder.element('ram:ApplicableHeaderTradeSettlement', nest: () {
      // BT-83 — the reference the payer quotes with the transfer; it comes
      // before the currency in the schema's order.
      if (paymentMeansOf(input) == PaymentMeans.creditTransfer) {
        final reference = paymentReferenceFor(
          account: input.iban,
          invoiceNumber: invoice.number,
          creditNote: invoice.isCreditNote,
          legalSnapshot: invoice.legalSnapshot,
          rules: input.paymentReferenceRules,
        );
        if (reference.isNotEmpty) ram('PaymentReference', reference);
      }
      ram('InvoiceCurrencyCode', invoice.currency);
      paymentMeans();
      // One group per rate — CII's equivalent of the UBL subtotals.
      for (final (i, total) in totals.breakdown.indexed) {
        taxGroup(total, statesTaxPoint: i == 0);
      }
      billingPeriod();
      paymentTerms();
      monetarySummation();
      precedingInvoice();
    });
  }

  /// BG-3 -- the invoice a credit note credits, with its date (#4558); a
  /// replacement names the invoice it replaces, a final invoice the deposit
  /// invoice it takes off. The schema has room for one: a replacement keeps
  /// it for the invoice it replaces.
  void precedingInvoice() {
    final preceding = input.preceding ??
        (invoice.replacesNumber.isEmpty ? input.deposits.firstOrNull : null);
    if (preceding != null) {
      builder.element('ram:InvoiceReferencedDocument', nest: () {
        ram('IssuerAssignedID', preceding.number);
        builder.element('ram:FormattedIssueDateTime', nest: () {
          builder
            ..namespace(
                'urn:un:unece:uncefact:data:standard:QualifiedDataType:100',
                'qdt')
            ..element('qdt:DateTimeString', nest: () {
              builder
                ..attribute('format', '102')
                ..text(ymd(preceding.issuedAt));
            });
        });
      });
    } else if (invoice.replacesNumber.isNotEmpty) {
      builder.element('ram:InvoiceReferencedDocument', nest: () {
        ram('IssuerAssignedID', invoice.replacesNumber);
      });
    }
  }

  /// BT-81 and BT-84 — how to pay, and for a transfer the account it goes to.
  void paymentMeans() {
    final means = paymentMeansOf(input);
    if (means == null) return;
    builder.element('ram:SpecifiedTradeSettlementPaymentMeans', nest: () {
      ram('TypeCode', means.code);
      if (means != PaymentMeans.creditTransfer) return;
      builder.element('ram:PayeePartyCreditorFinancialAccount', nest: () {
        ram('IBANID', input.iban.replaceAll(' ', ''));
      });
    });
  }

  /// BG-23 -- the VAT of one rate. The day of the VAT is one for the whole invoice, but CII has its place inside a rate: the
  /// group that [statesTaxPoint] carries it, and the rules of EN 16931 refuse it in a second one (CII-SR-461).
  void taxGroup(InvoiceVatTotal total, {required bool statesTaxPoint}) {
    builder.element('ram:ApplicableTradeTax', nest: () {
      money('CalculatedAmount', sign * total.vatCents);
      ram('TypeCode', 'VAT');
      if (total.category != 'S') {
        // #2440 — BT-120 per category: the rate's own reason first.
        final reason = total.exemptionReason.isNotEmpty
            ? total.exemptionReason
            : totals.exemptionText;
        if (reason.isNotEmpty) ram('ExemptionReason', reason);
      }
      money('BasisAmount', sign * total.netCents);
      ram('CategoryCode', total.category);
      if (total.category != 'S' && totals.exemptionCode.isNotEmpty) {
        ram('ExemptionReasonCode', totals.exemptionCode);
      }
      // BT-7 -- the day the money of a deposit came in, as the UBL states it
      if (invoice.depositReceivedOn case final day? when statesTaxPoint) {
        builder.element('ram:TaxPointDate', nest: () => builder.element('udt:DateString', attributes: {'format': '102'}, nest: ymd(day)));
      }
      if (total.category != 'O') {
        ram('RateApplicablePercent', percentText(total.percent));
      }
    });
  }

  void billingPeriod() {
    final period = _periodDates(invoice.period);
    if (period == null) return;
    builder.element('ram:BillingSpecifiedPeriod', nest: () {
      date('StartDateTime', period.start);
      date('EndDateTime', period.end);
    });
  }

  void paymentTerms() {
    final dueDate = input.dueDate;
    final terms = input.paymentTerms.trim();
    if (dueDate == null && terms.isEmpty) return;
    builder.element('ram:SpecifiedTradePaymentTerms', nest: () {
      if (terms.isNotEmpty) ram('Description', terms);
      if (dueDate != null) date('DueDateDateTime', dueDate);
    });
  }

  void monetarySummation() {
    builder.element('ram:SpecifiedTradeSettlementHeaderMonetarySummation',
        nest: () {
      money('LineTotalAmount', sign * totals.netCents);
      money('TaxBasisTotalAmount', sign * totals.netCents);
      money('TaxTotalAmount', sign * totals.taxCents,
          {'currencyID': invoice.currency});
      // The grand total is the gross the member was charged; on a credit
      // note, the gross it credits.
      money('GrandTotalAmount',
          statesCredit ? sign * invoice.totalCents : totals.chargesCents);
      if (!statesCredit && totals.prepaidCents > 0) {
        money('TotalPrepaidAmount', totals.prepaidCents);
      }
      // The solde — what is left to pay (or to give back).
      money('DuePayableAmount', sign * invoice.totalCents);
    });
  }
}


/// 'yyyy-MM' → the month's first and last day.
({DateTime start, DateTime end})? _periodDates(String? period) {
  if (period == null) return null;
  final parts = period.split('-');
  if (parts.length < 2) return null;
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  if (year == null || month == null) return null;
  return (start: DateTime(year, month), end: DateTime(year, month + 1, 0));
}
