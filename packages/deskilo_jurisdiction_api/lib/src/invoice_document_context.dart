// SPDX-License-Identifier: AGPL-3.0-or-later

import 'supply_nature.dart';

/// One party of an invoice document, as frozen on the document at issue.
class DocumentParty {
  const DocumentParty({
    this.name = '',
    this.street = '',
    this.city = '',
    this.postalCode = '',
    this.subdivision = '',
    this.country = '',
    this.vatId = '',
    this.legalId = '',
    this.endpointScheme = '',
    this.endpointId = '',
  });

  final String name;
  final String street;
  final String city;
  final String postalCode;

  /// The province or state code, '' when none.
  final String subdivision;

  /// ISO 3166-1 alpha-2.
  final String country;
  final String vatId;

  /// The company register number.
  final String legalId;

  /// The electronic address scheme and identifier ('' when none).
  final String endpointScheme;
  final String endpointId;
}

/// One supply position, already worded and priced by the host.
class DocumentLine {
  const DocumentLine({
    required this.text,
    required this.quantity,
    required this.grossMinor,
    required this.netMinor,
    required this.vatPercent,
    this.vatCategory = '',
    this.nature = SupplyNature.service,
    this.placeCountry = '',
    this.exact,
  });

  /// The localized position wording, as the PDF prints it.
  final String text;
  final int quantity;

  /// The position's total in minor units, VAT included (negative on a
  /// reversal).
  final int grossMinor;

  /// The same total without VAT, split by the host's own exact rule so every
  /// syntax states the same net.
  final int netMinor;
  final double vatPercent;

  /// The UNCL5305 category frozen on the line; '' when none.
  final String vatCategory;

  /// What the line sells: beside [vatCategory] it says why a line has no VAT.
  final SupplyNature nature;

  /// The country of the building of work abroad, ISO 3166-1 alpha-2; '' on every other line.
  final String placeCountry;

  /// #4162 -- a commercial line's exact statement; null on a legacy line,
  /// which states its integer [quantity] as before. When set, [netMinor] is
  /// the net the server froze.
  final DocumentLineExact? exact;
}

/// #4162 -- the exact quantity and price of a commercial line, as the host's
/// structured invoice states them: decimal texts, never rounded to an integer.
class DocumentLineExact {
  const DocumentLineExact({
    required this.quantity,
    required this.unitCode,
    required this.unitLabel,
    required this.unitPrice,
  });

  /// The exact decimal quantity, positive.
  final String quantity;

  /// The reviewed UN/ECE unit code ('KGM', 'HUR').
  final String unitCode;

  /// The unit as the document prints it ('kg', 'h').
  final String unitLabel;

  /// The entered net unit price as exact decimal text, positive.
  final String unitPrice;
}

/// The VAT of one rate, category and [nature], in minor units.
class DocumentVatTotal {
  const DocumentVatTotal({
    required this.percent,
    required this.category,
    required this.netMinor,
    required this.vatMinor,
    this.nature = SupplyNature.service,
    this.dueWhenPaid = false,
  });

  final double percent;
  final String category;
  final int netMinor;
  final int vatMinor;

  /// Whether this tax falls due when the money arrives. One rate has two entries where goods fall due at their delivery
  /// and services wait for the money.
  final bool dueWhenPaid;

  /// What this part of the category sells; a reverse charge at home and one abroad are two entries.
  final SupplyNature nature;
}

/// How a document is paid, by the method its order agreed on. A profile states it
/// in the codes of its own country.
enum DocumentPaymentMeans {
  /// To the account of the document.
  creditTransfer,
  card,
  cash,
  cheque,

  /// Through an online wallet, named in [InvoiceDocumentContext.paymentService].
  onlineService,
}

/// Everything an invoice profile renders from. The host computes the figures
/// ONCE (the totals rule the other syntaxes read too) and hands them over, so
/// a profile never reaches for the invoice model or the tax reference of the
/// application and the renderings of one invoice cannot disagree. Lists are
/// not modifiable.
class InvoiceDocumentContext {
  InvoiceDocumentContext({
    required this.number,
    required this.issuedAt,
    required this.currency,
    required this.currencyExponent,
    required this.creditNote,
    required this.seller,
    required this.buyer,
    required List<DocumentLine> lines,
    required List<DocumentVatTotal> vatBreakdown,
    required this.payableMinor,
    this.replacesNumber = '',
    this.sellerVatRegistered = true,
    this.sellerCashAccounting = false,
    this.sellerFlatRate = '',
    this.madeOn = '',
    this.category = '',
    this.exemptionText = '',
    this.dueDate,
    this.iban = '',
    this.paymentMeans,
    this.paymentService = '',
    this.stampDutyMinor,
    this.transmitterId = '',
    this.progressive = '',
    this.period = '',
    this.correctedIssuedAt,
    Set<String> euMemberStates = const {},
    Map<String, String> euCodeAliases = const {},
  }) : euMemberStates = Set.unmodifiable(euMemberStates),
       euCodeAliases = Map.unmodifiable(euCodeAliases),
       lines = List.unmodifiable(lines),
       vatBreakdown = List.unmodifiable(vatBreakdown);

  final String number;
  final DateTime issuedAt;
  final String currency;

  /// The number of minor-unit decimals of [currency] (2 for EUR, 0 for JPY).
  final int currencyExponent;
  final bool creditNote;

  /// The number of the document this one replaces or credits; '' when none.
  final String replacesNumber;
  final DocumentParty seller;
  final DocumentParty buyer;

  /// The supply positions in document order.
  final List<DocumentLine> lines;

  /// The VAT breakdown of those positions.
  final List<DocumentVatTotal> vatBreakdown;

  /// What is still to pay, in minor units (0 or less: nothing to pay).
  final int payableMinor;

  /// Whether the seller charges VAT under the ordinary regime.
  final bool sellerVatRegistered;

  /// Whether the seller settled its VAT when it is paid, as the document froze it when it was issued: the fact its printed
  /// sentence reads too.
  final bool sellerCashAccounting;

  /// The flat-rate regime the seller was under when the document was issued (`associations`), empty for the ordinary one.
  final String sellerFlatRate;

  /// The day the file is made, in the time zone of the business (ISO); empty where nobody said. A format reads it where a
  /// code is only accepted from a certain day.
  final String madeOn;

  /// The document's tax category when it has one for the whole ('' else).
  final String category;
  final String exemptionText;
  final DateTime? dueDate;
  final String iban;

  /// How the document is paid; null when no method is known, or one without a
  /// means of its own.
  final DocumentPaymentMeans? paymentMeans;

  /// The name of the online wallet, as its brand writes it; '' for every other
  /// means.
  final String paymentService;

  /// The stamp duty the host found owed, in minor units; null when none.
  final int? stampDutyMinor;

  /// The intermediary that transmits the file; '' when the seller sends.
  final String transmitterId;

  /// The sender's own unique id for the file, already resolved by the host.
  final String progressive;

  /// The billing period the document covers as the host states it
  /// ('yyyy-MM'), '' when none.
  final String period;

  /// The issue date of the document this one corrects, when the host knows it
  /// (a correction states it); null otherwise.
  final DateTime? correctedIssuedAt;

  /// The ISO codes of the EU member states of the workspace's tax reference,
  /// so a profile that files a buyer's VAT number as an EU one need not read
  /// the reference itself.
  final Set<String> euMemberStates;

  /// The alias codes the reference accepts for a member state, alias ->
  /// canonical (`EL` -> `GR`): a VAT-number prefix is resolved through this
  /// before it is looked up in [euMemberStates].
  final Map<String, String> euCodeAliases;
}
