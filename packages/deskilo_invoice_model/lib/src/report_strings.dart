// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1061 / #1048 task 3.1 — the words a document needs, as DATA.
//
// The report-data builders reached `AppLocalizations` through a
// `BuildContext`, which tied the document layer to the widget layer and
// cost two real things: a builder could not be unit-tested without
// pumping a widget, and `tool/report.dart` — pure Dart, never Flutter —
// could not call them, which is why `report_sample_data.dart` exists as
// a SECOND implementation of the same field shapes.
//
// `LetterStrings` in `report_letter_layouts.dart` is this seam already
// done right, and this is deliberately its twin: a plain value object
// with ENGLISH defaults, so the domain renders without Flutter, and the
// app passes its localized copy (`reportStringsOf`) at the widget
// boundary.
//
// Not a second localization mechanism: the ARB files stay the one source
// of words, and `reportStringsOf` is the single place that reads them
// for a document. Per-language templates and reader-language resolution
// are untouched; only HOW the resolved words reach a builder changes.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Courtesy, Currencies;

class ReportStrings {
  const ReportStrings({
    this.localeName,
    this.dateLocale,
    this.formatLocale,
    this.correctionReasonLine = _correctionReason,
    this.depositReceivedLine = _depositReceived,
    this.paymentTermsDefault = 'Payment on receipt.',
    this.latePenaltyDefault =
        'Late-payment penalty: three times the statutory interest rate.',
    this.recoveryDefault =
        'Fixed recovery indemnity for collection costs: €40.',
    this.escompteDefault = 'No discount for early payment.',
    this.accessorySupplements = 'Accessory supplements',
    this.levelReservations = 'Level reservations',
    this.officeReservations = 'Office reservations',
    this.deskReservations = 'Desk reservations',
    this.lineAdjustment = 'Adjustment',
    this.categoryPayment = 'Payment',
    this.categoryExpense = 'Expense reimbursement',
    this.categorySubscription = 'Subscription',
    this.categoryOverage = 'Overage',
    this.categoryAdjustment = 'Adjustment',
    this.categoryService = 'Service',
    this.courtesyMr = 'Mr',
    this.courtesyMrs = 'Ms',
    this.paymentsCredits = 'Payments & credits',
    this.agreementExtraHalfDay = 'Extra half-day',
    this.ownPricesOverview = 'Price overview',
    this.ownPricesAgreement = 'Agreement',
    this.priceNotSet = 'Not set',
    this.priceFree = 'Free of charge',
    this.priceWhenExtra = 'per half-day beyond the included ones',
    this.priceWhenService = 'each time you take it',
    this.priceWhenPlace = 'per half-day, booked as a whole',
    this.priceWhenAccessory = 'per half-day at a place that has it',
    this.priceWhenPackage = _priceWhenPackage,
    this.pricesWithVat = 'Prices include VAT.',
    this.pricesWithSalesTax = 'Prices include sales tax.',
    this.pricesWithoutVat = 'No VAT is charged.',
    this.ownPricesSince = _ownPricesSince,
    this.ownPricesAsOf = _ownPricesAsOf,
    this.ownPricesNext = _ownPricesNext,
    this.ownPricesDiscount = _ownPricesDiscount,
    this.ownPricesHalfDays = _ownPricesHalfDays,
    this.ownPricesPlaces = _ownPricesPlaces,
    this.eventTypePayment = 'Payment',
    this.paymentsPendingTag = 'pending validation',
    this.awaitingVerification = 'Awaiting verification',
    this.overage = _overage,
    this.participation = _participation,
    this.subscription = _subscription,
    this.participationMonth = _participationMonth,
    this.subscriptionMonth = _subscriptionMonth,
    this.nameDashLabel = '{name} — {label}',
    this.cancelledLine = _cancelledLine,
    this.creditedLine = _creditedLine,
    this.exemptCertificate = 'Exemption certificate',
    this.noVatGoodsExported = 'No VAT charged: goods exported outside the European Union.',
    this.noVatServicesOutside = 'No VAT charged: services supplied outside the European Union.',
    this.noVatGoodsAndServicesOutside =
        'No VAT charged: goods exported and services supplied outside the European Union.',
    this.noVatReverseCharge = 'Reverse charge: the customer owes the VAT.',
    this.daysOpen = _daysOpen,
    this.daysLate = _daysLate,
    this.unitQuantity = _noUnitWords,
    this.ownUnitQuantity = _ownUnitQuantity,
    this.onDate = _onDate,
    this.countryName = _countryCode,
    this.paymentMethodLine = _paymentMethodLine,
    this.termsDue = _termsDue,
    this.termsDiscount = _termsDiscount,
    this.termsLatePenalty = _termsLatePenalty,
    this.termsRecovery = _termsRecovery,
    this.taxRuleIssuing = _taxRuleIssuing,
    this.taxRuleRate = _taxRuleRate,
    this.taxRuleRead = _taxRuleRead,
    this.percentText = _percentText,
    this.moneyText = _moneyText,
  });

  /// #3652 -- the label of a whole-bookable place on a statement ("Desk 4 —
  /// Desk reservations"): ONE message holding `{name}` and `{label}`, so the
  /// separator and the order belong to the language.
  final String nameDashLabel;

  /// [name] with the supplement [label], in the language's own order.
  String supplementOf(String name, String label) =>
      nameDashLabel.replaceAll('{name}', name).replaceAll('{label}', label);

  /// The line a credit note says its recorded reason with: a reason of the
  /// app's list in the words of the document's language, own words as written.
  final String Function(String reason) correctionReasonLine;

  /// The line a deposit invoice says the day its money came in with.
  final String Function(String date) depositReceivedLine;

  /// The l10n bundle's locale — `en`, `fr` — for the month NAMES; null
  /// (no bundle) renders with intl's default, as the builders always did.
  final String? localeName;

  /// The widget tree's locale for dates and month labels; null renders
  /// with intl's default. Two sources because the builders always had
  /// two (`AppLocalizations.localeName` vs `Localizations.localeOf`),
  /// and a document must not change by a byte for this seam.
  final String? dateLocale;

  /// #3484 — the member's format locale (`AppFormat.locale`): what intl's
  /// default locale was before the app stopped writing that global. A
  /// document's amounts read in it, and so do its dates when [dateLocale]
  /// is null, so every rendered byte stays what it was.
  final String? formatLocale;

  /// The locale a document's dates read in: [dateLocale], else
  /// [formatLocale].
  String? get documentDateLocale => dateLocale ?? formatLocale;

  final String paymentTermsDefault;
  final String latePenaltyDefault;
  final String recoveryDefault;
  final String escompteDefault;

  final String accessorySupplements;
  final String levelReservations;
  final String officeReservations;
  final String deskReservations;
  final String lineAdjustment;
  final String categoryPayment;
  final String categoryExpense;
  final String categorySubscription;
  final String categoryOverage;
  final String categoryAdjustment;
  final String categoryService;
  final String courtesyMr;
  final String courtesyMrs;
  final String paymentsCredits;
  final String agreementExtraHalfDay;

  /// The title of a member's prices before and after something is agreed.
  final String ownPricesOverview, ownPricesAgreement;

  /// What stands for an amount nobody set, and for one set to nothing.
  final String priceNotSet, priceFree;

  /// The unit and the trigger of a price that is paid only on use; a package names its days.
  final String priceWhenExtra, priceWhenService, priceWhenPlace, priceWhenAccessory;
  final String Function(int days) priceWhenPackage;

  /// Whether the prices hold a tax.
  final String pricesWithVat, pricesWithSalesTax, pricesWithoutVat;

  /// The day a member's prices apply from, the day of a price list, and the day the next deal begins.
  final String Function(String day) ownPricesSince, ownPricesAsOf, ownPricesNext;

  /// The discount of a deal, its rate formatted.
  final String Function(String rate) ownPricesDiscount;

  /// The half-days a share includes in a month, and the places booked without a price.
  final String Function(int count, String month, String share) ownPricesHalfDays;
  final String Function(String names) ownPricesPlaces;
  final String eventTypePayment;
  final String paymentsPendingTag;

  /// #4959 -- what an invoice still owes when its payment was matched under a resolution this app does not know.
  final String awaitingVerification;

  /// Plural-bearing sentences are FUNCTIONS: the rule belongs to the
  /// language and the ARB already expresses it — carried across, never
  /// re-implemented here.
  final String Function(int extra) overage;
  /// The rate arrives already formatted in the document's format locale
  /// (`100 %` in French, `100%` in English): the app formats it, never the
  /// message.
  final String Function(String pct) participation;
  final String Function(String pct) subscription;
  final String Function(String month, String pct) participationMonth;
  final String Function(String month, String pct) subscriptionMonth;

  String courtesyWord(Courtesy courtesy) => switch (courtesy) {
        Courtesy.none => '',
        Courtesy.mr => courtesyMr,
        Courtesy.mrs => courtesyMrs,
      };

  static String _overage(int extra) => '$extra extra half-days';

  /// #3809 — a charge taken back, printed from its frozen facts.
  final String Function(String what) cancelledLine;
  static String _cancelledLine(String what) => 'Cancelled: $what';

  /// #4162 -- a credit-note line's note in the structured invoice (BT-127):
  /// the line of the invoice it credits, by its position there.
  final String Function(int line, String number) creditedLine;
  static String _creditedLine(int line, String number) =>
      'Credits line $line of invoice $number';

  /// What precedes the number of the certificate a customer buys free of a sales tax by.
  final String exemptCertificate;

  /// Why goods for a customer outside the Union bear no VAT.
  final String noVatGoodsExported;

  /// Why services for a customer outside the Union bear no VAT.
  final String noVatServicesOutside;

  /// Why an invoice of both for a customer outside the Union bears no VAT.
  final String noVatGoodsAndServicesOutside;

  /// Why a document bears no VAT where the customer owes it.
  final String noVatReverseCharge;

  /// #3768 -- how long a reminded invoice has been open, with the plural of
  /// the day count in the document's language (`days_open_text`).
  /// How long a payment is late, as a whole line.
  final String Function(int days) daysLate;
  static String _daysLate(int days) => days == 1 ? 'Overdue by 1 day' : 'Overdue by $days days';

  final String Function(int days) daysOpen;
  static String _daysOpen(int days) =>
      days == 1 ? 'Open for 1 day' : 'Open for $days days';
  /// A quantity with its unit in the document's language and number
  /// ("2 days") by the unit's code; null for a unit the business named itself.
  final String? Function(String unitCode, num count) unitQuantity;
  static String? _noUnitWords(String unitCode, num count) => null;
  /// A quantity kept as text (`12500.5`) in the numbers of the document's language, with the unit the business named
  /// itself after it (`12 500,5 mot`).
  final String Function(String quantity, String unit) ownUnitQuantity;
  static String _ownUnitQuantity(String quantity, String unit) => '$quantity $unit';
  /// The day a sale was supplied on, in words: "on 22 Dec 2026".
  final String Function(String date) onDate;
  static String _onDate(String date) => 'on $date';
  /// #3649 -- a country's name in the document's language, for the last line
  /// of an address abroad; without the app's names, the code itself.
  final String Function(String code) countryName;
  static String _countryCode(String code) => code;

  /// The sentence that says how a document will be paid, from the server's word for the method; without the app's names,
  /// the word itself. '' for a word the app does not know.
  final String Function(String method) paymentMethodLine;
  static String _paymentMethodLine(String method) => 'Payment method: $method';
  static String _participation(String pct) => 'Participation $pct';
  static String _subscription(String pct) => 'Subscription $pct';
  static String _participationMonth(String month, String pct) => '$month $pct';
  static String _subscriptionMonth(String month, String pct) =>
      'Subscription $month $pct';

  /// #4522 -- the clauses a payment-term profile states, in the document's language: when payment is due ([days] after the
  /// document's date, to the end of that month when [endOfMonth]), the early-payment discount, the late penalty's yearly rate
  /// and the recovery indemnity. A rate and an amount arrive formatted by [percentText] and [moneyText].
  final String Function(int days, bool endOfMonth) termsDue;
  final String Function(String pct, int days) termsDiscount;
  final String Function(String rate) termsLatePenalty;
  final String Function(String amount) termsRecovery;

  /// A percent and an amount of money in the document's format locale; the app passes its formatters.
  final String Function(double pct) percentText;
  final String Function(int minor, String currency) moneyText;

  static String _termsDue(int days, bool endOfMonth) {
    final unit = days == 1 ? 'day' : 'days';
    return switch ((days, endOfMonth)) {
      (0, false) => 'Payment on receipt.',
      (0, true) => 'Payment due at the end of the invoice month.',
      (_, false) => 'Payment due $days $unit after the invoice date.',
      (_, true) => 'Payment due $days $unit after the invoice date, end of month.',
    };
  }

  /// The name of a country's conditions for issuing an invoice.
  final String Function(String country) taxRuleIssuing;
  static String _taxRuleIssuing(String country) => 'Invoicing rules for $country';

  /// The name of the rule behind one tax rate, the rate already formatted.
  final String Function(String rate, String country) taxRuleRate;
  static String _taxRuleRate(String rate, String country) => 'Rate $rate for $country';

  /// Which version of [rule] a document read, and on which day. An empty
  /// `from` is the rule's first version; `ofCorrected` says the day is the
  /// tax point of the invoice a credit note corrects.
  final String Function(String rule, String from, String on, {required bool ofCorrected}) taxRuleRead;
  static String _taxRuleRead(String rule, String from, String on, {required bool ofCorrected}) =>
      '$rule, ${from.isEmpty ? 'first version' : 'version from $from'}, read on $on'
      '${ofCorrected ? ', the tax point of the corrected invoice' : ''}';

  static String _depositReceived(String date) => 'Payment received on $date';
  static String _correctionReason(String reason) => 'Reason for the credit note: $reason';
  static String _termsDiscount(String pct, int days) =>
      'Discount of $pct for payment within $days ${days == 1 ? 'day' : 'days'}.';
  static String _termsLatePenalty(String rate) => 'Late-payment penalty: $rate per year.';
  static String _termsRecovery(String amount) => 'Fixed recovery indemnity for collection costs: $amount.';
  static String _priceWhenPackage(int days) => days == 1 ? 'for 1 day, when you buy it' : 'for $days days, when you buy it';
  static String _ownPricesSince(String day) => 'These prices apply since $day.';
  static String _ownPricesAsOf(String day) => 'Prices as of $day.';
  static String _ownPricesNext(String day) => 'A new deal is confirmed and applies from $day.';
  static String _ownPricesDiscount(String rate) => 'A discount of $rate on places and accessories is already taken off.';
  static String _ownPricesHalfDays(int count, String month, String share) =>
      '${count == 1 ? '1 half-day' : '$count half-days'} in $month ($share of the open days)';
  static String _ownPricesPlaces(String names) => 'Booking as a whole: $names';
  static String _percentText(double pct) =>
      '${pct == pct.roundToDouble() ? pct.toStringAsFixed(0) : pct.toString()}%';
  static String _moneyText(int minor, String currency) {
    final digits = Currencies.isKnown(currency) ? Currencies.minorDigits(currency) : 2;
    final perMajor = Currencies.isKnown(currency) ? Currencies.minorPerMajor(currency) : 100;
    return '${(minor / perMajor).toStringAsFixed(digits)} $currency'.trim();
  }
}
