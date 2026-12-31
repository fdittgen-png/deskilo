// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a small business sold in a year, against each limit of its country. The server answers it (small_business_turnover_v1);
// the same rule stands here for the Demo and for a server that has no such answer yet.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import 'small_business_threshold.dart';

/// Whose turnover is asked for, and of which year.
typedef SmallBusinessAsk = ({String workspaceId, String country, String currency, int year});

/// Reads the turnover, and keeps that somebody has read what the till changed.
abstract interface class SmallBusinessTurnoverReader {
  /// The turnover of a year; null from a server that cannot say it yet.
  Future<SmallBusinessTurnover?> read(SmallBusinessAsk ask);

  /// Somebody has read that only the till's sales passed the limit [limitKey] in the year of [ask].
  Future<void> tellTill(SmallBusinessAsk ask, String limitKey);
}

/// One invoice or receipt as the turnover takes it: net, below zero for what was given back. [unsaid] is the part of the
/// services whose document does not say what it sold.
typedef SoldDocument = ({DateTime at, DateTime day, bool till, String kind, String number, String currency, int goods, int services, int unsaid});

/// A document that could not be counted, with the amount it holds in its own currency.
typedef NotCountedDocument = ({String number, String currency, int amountMinor});

/// What a year leaves out where an invoice counts when it is paid: the net still open at its end with the number of
/// invoices, those that are paid while nobody recorded on which day, and those of which a part falls between two rules.
typedef OpenInvoices = ({int unpaidMinor, int unpaidCount, List<NotCountedDocument> undated, List<NotCountedDocument> betweenRules});

/// One limit with what was sold against it.
class SmallBusinessLimit {
  const SmallBusinessLimit({
    required this.key,
    required this.effect,
    required this.servicesOnly,
    required this.limitMinor,
    required this.measuredMinor,
    required this.tillMinor,
    this.passedOn,
    this.passedOnInvoices,
    this.tillTold = false,
    this.confirmed = true,
  });

  final String key;
  final ThresholdEffect effect;

  /// Whether only the services are measured; else everything sold.
  final bool servicesOnly;
  final int limitMinor;
  final int measuredMinor;

  /// How much of [measuredMinor] came from the till.
  final int tillMinor;

  /// The day the running sum was over the limit for the first time; a correction afterwards does not take it back.
  final DateTime? passedOn;

  /// The same day had the till not counted.
  final DateTime? passedOnInvoices;

  /// Whether somebody has confirmed to know that only the till passed it.
  final bool tillTold;
  final bool confirmed;

  /// Whether only the till's sales passed the limit.
  bool get passedByTill => passedOn != null && passedOnInvoices == null;

  /// Whether the exemption ends by this limit: once passed for the one that ends it at once, and with the year for the other,
  /// which a correction brings back under the limit while the year runs.
  bool get ends => passedOn != null && (effect == ThresholdEffect.immediate || measuredMinor > limitMinor);

  /// Whether the limit does not end the exemption but is close: from four fifths of it on.
  bool get isNear => !ends && measuredMinor >= limitMinor * _nearShare;
}

/// From this share of a limit on it is near.
const _nearShare = 0.8;

/// The turnover of one year.
class SmallBusinessTurnover {
  const SmallBusinessTurnover({
    required this.year,
    required this.turnoverMinor,
    required this.limits,
    this.unsaidMinor = 0,
    this.notCounted = const [],
    this.undated = const [],
    this.countedOn = CountedOn.issued,
    this.countedOnConfirmed = true,
    this.betweenRules = const [],
    this.unpaidMinor = 0,
    this.unpaidCount = 0,
    this.tillCounted = true,
  });

  final int year;
  final int turnoverMinor;
  final List<SmallBusinessLimit> limits;

  /// The part of the services whose invoices do not say what they sold.
  final int unsaidMinor;
  final List<NotCountedDocument> notCounted;

  /// The invoices that are paid while nobody recorded on which day, each with the amount that is therefore not counted.
  final List<NotCountedDocument> undated;

  /// Which day an invoice counts on here.
  final CountedOn countedOn;

  /// Whether a professional has confirmed the rule that says so.
  final bool countedOnConfirmed;

  /// The invoices of this year of which a part counts in no year: goods delivered, or money that came in, under a rule that
  /// asked for the day of the invoice, while this one asks for the day of delivery or of payment. Each has the net of that part.
  final List<NotCountedDocument> betweenRules;

  /// The sum of [betweenRules], in the currency of the business.
  int get betweenRulesMinor => betweenRules.fold(0, (sum, d) => sum + d.amountMinor);

  /// What is invoiced and not yet paid, net, where an invoice counts when it is paid; below zero where more is to be given back.
  final int unpaidMinor;

  /// How many invoices [unpaidMinor] is made of.
  final int unpaidCount;

  /// This turnover where money received counts, by [rule], with what it therefore leaves out.
  SmallBusinessTurnover countedWhenPaid(OpenInvoices open, CountedOnRule rule) => SmallBusinessTurnover(
    year: year,
    turnoverMinor: turnoverMinor,
    limits: limits,
    unsaidMinor: unsaidMinor,
    notCounted: notCounted,
    tillCounted: tillCounted,
    countedOn: rule.countedOn,
    countedOnConfirmed: rule.confirmed,
    betweenRules: open.betweenRules,
    unpaidMinor: open.unpaidMinor,
    unpaidCount: open.unpaidCount,
    undated: open.undated,
  );

  /// Whether what is not yet paid would bring the turnover near a limit it is not near without it: the smaller number then
  /// needs its explanation.
  bool get unpaidMatters =>
      unpaidMinor > 0 && limits.any((l) => !l.ends && !l.isNear && l.measuredMinor + unpaidMinor >= l.limitMinor * _nearShare);

  /// False where the server does not count the till yet, so its sales are missing here.
  final bool tillCounted;
}

/// What [line] was sold as: goods, a service, or null where it does not say.
bool? _soldGoods(InvoiceLine line) {
  final said = [line.sells, line.exactFacts?.sells];
  if (line.sellsGoods || said.contains('goods')) return true;
  final service = said.contains('service') || line.deposit?.asksFor == 'service';
  return service || line.exactFacts?.supply == CommercialSupply.property ? false : null;
}

/// The [invoices] that count: not voided, and without the settlements that merely regroup invoices counted already. The day is
/// the day of issue, by [dayOf].
List<SoldDocument> soldByInvoice(Iterable<Invoice> invoices, DateTime Function(DateTime) dayOf) => [
  for (final i in invoices)
    if (!i.isVoided && i.settles.isEmpty) _soldOn(i, dayOf(i.issuedAt)),
];

SoldDocument _soldOn(Invoice i, DateTime day) {
  final sold = soldSplitOf(i);
  return (
    at: i.issuedAt,
    day: day,
    till: false,
    kind: 'invoice',
    number: i.number,
    currency: i.currency,
    goods: sold.goods,
    services: sold.services,
    unsaid: sold.unsaid,
  );
}

/// What was sold, net: goods, services, and the part of the services whose lines do not say what they sold.
typedef SoldAmounts = ({int goods, int services, int unsaid});

/// The net of [i] as the limit takes it.
SoldAmounts soldSplitOf(Invoice i) {
  // a credit note without its tax totals counts what it gives back
  final net = i.vatTotals.isEmpty && i.totalCents < 0 ? i.totalCents : i.netCents;
  return soldSplitOfLines(i.lines, net: net);
}

/// The net of [lines] by what they sold; [net] is what the document says they come to, else their sum.
SoldAmounts soldSplitOfLines(List<InvoiceLine> lines, {int? net}) {
  final kinds = [for (final l in lines) (goods: _soldGoods(l), net: l.authoritativeNetCents)];
  final whole = net ?? kinds.fold<int>(0, (a, k) => a + k.net);
  int sum({required bool goods}) => kinds.where((k) => k.goods == goods).fold(0, (a, k) => a + k.net);
  final goods = kinds.isNotEmpty && kinds.every((k) => k.goods ?? false) ? whole : sum(goods: true);
  return (
    goods: goods,
    services: whole - goods,
    unsaid: kinds.isEmpty || kinds.any((k) => k.goods == null) ? whole - goods - sum(goods: false) : 0,
  );
}

/// The turnover [ask] is about, from what was [sold]: the twin of the server's small_business_turnover_of. [asOf] is the day whose
/// limits hold, [told] the keys somebody has confirmed.
SmallBusinessTurnover smallBusinessTurnoverOf({
  required SmallBusinessAsk ask,
  required Iterable<SoldDocument> sold,
  required String asOf,
  TaxReferenceSet? reference,
  Set<String> told = const {},
  bool tillCounted = true,
}) {
  final own = sold.where((s) => s.day.year == ask.year).toList()..sort((a, b) => a.at.compareTo(b.at));
  bool counts(SoldDocument s) => s.currency.toUpperCase() == ask.currency.toUpperCase();
  final counted = own.where(counts).toList();

  int measure(SoldDocument s, SmallBusinessThreshold t) => t.servicesOnly ? s.services : s.goods + s.services;
  // the limits for goods hold from the first goods on
  DateTime? passed(SmallBusinessThreshold t, Iterable<SoldDocument> documents) {
    var sum = 0;
    var goods = false;
    for (final s in documents) {
      sum += measure(s, t);
      goods = goods || s.goods > 0;
      // over the limit: exactly at it is not passed
      if (sum > t.cents && (goods || !t.forGoods)) return s.day;
    }
    return null;
  }

  return SmallBusinessTurnover(
    year: ask.year,
    turnoverMinor: counted.fold(0, (a, s) => a + s.goods + s.services),
    unsaidMinor: counted.fold(0, (a, s) => a + s.unsaid),
    tillCounted: tillCounted,
    notCounted: [
      for (final s in own)
        if (!counts(s)) (number: s.number, currency: s.currency, amountMinor: s.goods + s.services),
    ],
    limits: [
      for (final t in smallBusinessThresholds(country: ask.country, currency: ask.currency, asOf: asOf, reference: reference))
        if (!t.forGoods || counted.any((s) => s.goods > 0))
          SmallBusinessLimit(
            key: t.key,
            effect: t.effect,
            servicesOnly: t.servicesOnly,
            limitMinor: t.cents,
            measuredMinor: counted.fold(0, (a, s) => a + measure(s, t)),
            tillMinor: counted.where((s) => s.till).fold(0, (a, s) => a + measure(s, t)),
            passedOn: passed(t, counted),
            passedOnInvoices: passed(t, counted.where((s) => !s.till)),
            tillTold: told.contains(t.key),
            confirmed: t.confirmed,
          ),
    ],
  );
}

/// The running year of a business and the year before it.
typedef SmallBusinessStanding = ({SmallBusinessTurnover running, SmallBusinessTurnover before});

/// One thing a business is told about a limit; [ended] when it was passed the year before.
typedef SmallBusinessAlert = ({SmallBusinessTurnover year, SmallBusinessLimit limit, bool ended});

/// What an exempt business is told, the most urgent first: an exemption that ended with the year before, a limit passed at
/// once, one of those near, then the limits that end the exemption with the year. Of two limits measured alike the lower says
/// nothing more once the higher is passed.
List<SmallBusinessAlert> smallBusinessAlerts(SmallBusinessStanding standing) {
  List<SmallBusinessLimit> spoken(SmallBusinessTurnover y, bool Function(SmallBusinessLimit) wanted) => [
    for (final l in y.limits)
      if (wanted(l) &&
          !y.limits.any((o) => o.servicesOnly == l.servicesOnly && o.limitMinor > l.limitMinor && o.ends))
        l,
  ];
  int rank(SmallBusinessLimit l) =>
      (l.effect == ThresholdEffect.immediate ? 0 : 2) + (l.ends ? 0 : 1);
  return [
    for (final l in spoken(standing.before, (l) => l.ends)) (year: standing.before, limit: l, ended: true),
    for (final l in spoken(standing.running, (l) => l.ends || l.isNear)..sort((a, b) => rank(a).compareTo(rank(b))))
      (year: standing.running, limit: l, ended: false),
  ];
}

/// The limits of both years that only the till passed, and that nobody has confirmed to know.
List<SmallBusinessAlert> smallBusinessTillNews(SmallBusinessStanding standing) => [
  for (final y in [standing.running, standing.before])
    for (final l in y.limits)
      if (l.passedByTill && !l.tillTold) (year: y, limit: l, ended: identical(y, standing.before)),
];
