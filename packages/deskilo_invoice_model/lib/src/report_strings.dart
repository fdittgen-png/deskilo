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
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Courtesy;

class ReportStrings {
  const ReportStrings({
    this.localeName,
    this.dateLocale,
    this.formatLocale,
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
    this.eventTypePayment = 'Payment',
    this.paymentsPendingTag = 'pending validation',
    this.overage = _overage,
    this.participation = _participation,
    this.subscription = _subscription,
    this.participationMonth = _participationMonth,
    this.subscriptionMonth = _subscriptionMonth,
    this.nameDashLabel = '{name} — {label}',
    this.cancelledLine = _cancelledLine,
    this.creditedLine = _creditedLine,
    this.daysOpen = _daysOpen,
    this.countryName = _countryCode,
  });

  /// #3652 -- the label of a whole-bookable place on a statement ("Desk 4 —
  /// Desk reservations"): ONE message holding `{name}` and `{label}`, so the
  /// separator and the order belong to the language.
  final String nameDashLabel;

  /// [name] with the supplement [label], in the language's own order.
  String supplementOf(String name, String label) =>
      nameDashLabel.replaceAll('{name}', name).replaceAll('{label}', label);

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
  final String eventTypePayment;
  final String paymentsPendingTag;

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

  /// #3768 -- how long a reminded invoice has been open, with the plural of
  /// the day count in the document's language (`days_open_text`).
  final String Function(int days) daysOpen;
  static String _daysOpen(int days) =>
      days == 1 ? 'Open for 1 day' : 'Open for $days days';
  /// #3649 -- a country's name in the document's language, for the last line
  /// of an address abroad; without the app's names, the code itself.
  final String Function(String code) countryName;
  static String _countryCode(String code) => code;
  static String _participation(String pct) => 'Participation $pct';
  static String _subscription(String pct) => 'Subscription $pct';
  static String _participationMonth(String month, String pct) => '$month $pct';
  static String _subscriptionMonth(String month, String pct) =>
      'Subscription $month $pct';
}
