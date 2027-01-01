// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What entered and left each bank account, and how much of it nobody has
// explained yet, on the KPI contract (#1918). The SERVER computes it
// (`kpi_bank_movements`) from the imported statement lines, each placed by
// the bank's booking day and classified by where the line stands
// (`bank_line_status`); this layer names what it returns.
//
//   * the accounts of one currency are added; two currencies never are.
//     Where several accounts are added, the lines set aside as a transfer
//     between own accounts are left out of both sides; one account alone
//     keeps every line. The server says which lines those are: an answer
//     without its sums gives a figure for one account only;
//   * a duplicate line is no movement; a line set aside and a customer's
//     payment recorded without its invoice are counted and reported apart;
//   * a line is unexplained while it is open or to review, for what is left
//     of it (money out partly mapped to payments counts the rest);
//   * a transfer between two own accounts is in both accounts' own amounts;
//   * the owner's own money, put in or taken out, is no movement of the
//     business: it stands beside the figures and in none of them.
//
// Pure Dart: no Flutter, no l10n.
library;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'kpi_contract.dart';

export 'kpi_contract.dart';

const _bankTimeBasis =
    'the day the bank booked each statement line, whole months [from, to]; '
    'the accounts of one currency added without the transfers between them, '
    'two currencies never';

const _bankPrerequisites = ['imported bank statements'];

/// The module ids of the three bank figures.
const bankInflowsKpiId = 'cash.bank_inflows';
const bankOutflowsKpiId = 'cash.bank_outflows';
const bankUnallocatedKpiId = 'cash.bank_unallocated';

const _bankInflowsKpi = KpiDefinition(
  id: bankInflowsKpiId,
  version: 1,
  unit: 'currency_minor',
  timeBasis: _bankTimeBasis,
  dateBasis: KpiDateBasis.bankBookingDate,
  coverage: KpiCoverage.statementPeriods,
  dimensions: [],
  numerator: 'in_minor',
  denominator: '',
  aggregation: KpiAggregation.sum,
  permissions: ['viewAnalytics', 'viewFinances'],
  disclosure: KpiDisclosure.financial,
  prerequisites: _bankPrerequisites,
  minCohort: null,
);

const _bankOutflowsKpi = KpiDefinition(
  id: bankOutflowsKpiId,
  version: 1,
  unit: 'currency_minor',
  timeBasis: _bankTimeBasis,
  dateBasis: KpiDateBasis.bankBookingDate,
  coverage: KpiCoverage.statementPeriods,
  dimensions: [],
  numerator: 'out_minor',
  denominator: '',
  aggregation: KpiAggregation.sum,
  permissions: ['viewAnalytics', 'viewFinances'],
  disclosure: KpiDisclosure.financial,
  prerequisites: _bankPrerequisites,
  minCohort: null,
);

const _bankUnallocatedKpi = KpiDefinition(
  id: bankUnallocatedKpiId,
  version: 1,
  unit: 'currency_minor',
  timeBasis: _bankTimeBasis,
  dateBasis: KpiDateBasis.bankBookingDate,
  coverage: KpiCoverage.statementPeriods,
  dimensions: [],
  numerator: 'unexplained_minor',
  denominator: '',
  aggregation: KpiAggregation.sum,
  permissions: ['viewAnalytics', 'viewFinances'],
  disclosure: KpiDisclosure.financial,
  prerequisites: _bankPrerequisites,
  minCohort: null,
);

/// The bank figures, in catalogue order.
const bankKpis = <KpiDefinition>[
  _bankInflowsKpi,
  _bankOutflowsKpi,
  _bankUnallocatedKpi,
];

/// One account over the whole months asked, in its own currency.
class BankAccountMovements {
  const BankAccountMovements({
    required this.account,
    required this.currency,
    required this.firstDay,
    required this.lastDay,
    required this.coversPeriod,
    required this.inMinor,
    required this.outMinor,
    required this.unexplainedInMinor,
    required this.unexplainedOutMinor,
    required this.recordedInMinor,
    required this.setAsideInMinor,
    required this.setAsideOutMinor,
    required this.lines,
    this.ownTransferInMinor = 0,
    this.ownTransferOutMinor = 0,
    this.ownMoneyInMinor = 0,
    this.ownMoneyOutMinor = 0,
  });

  final String account;
  final String currency;

  /// The first and last day the account's statements cover, as calendar
  /// days (UTC midnight).
  final DateTime firstDay;
  final DateTime lastDay;

  /// Whether the statements cover every day of the months asked.
  final bool coversPeriod;
  final int inMinor;
  final int outMinor;
  final int unexplainedInMinor;
  final int unexplainedOutMinor;

  /// A customer's payment recorded from the line, its invoice still to name.
  final int recordedInMinor;
  final int setAsideInMinor;
  final int setAsideOutMinor;

  /// The lines counted: a duplicate is none.
  final int lines;

  /// Of the lines set aside, those that only moved between own accounts.
  final int ownTransferInMinor;
  final int ownTransferOutMinor;

  /// The owner's own money put in and taken out; [inMinor] and [outMinor] are without it.
  final int ownMoneyInMinor;
  final int ownMoneyOutMinor;

  /// What nobody has explained yet, in and out together.
  int get unexplainedMinor => unexplainedInMinor + unexplainedOutMinor;

  /// The figure [moduleId] shows of this account; [added] to others, it is without the transfers between them.
  int figure(String moduleId, {bool added = false}) => switch (moduleId) {
    bankInflowsKpiId => inMinor - (added ? ownTransferInMinor : 0),
    bankOutflowsKpiId => outMinor - (added ? ownTransferOutMinor : 0),
    _ => unexplainedMinor,
  };
}

/// The accounts of one currency, added.
class BankCurrencySum {
  const BankCurrencySum({
    required this.currency,
    required this.accounts,
    required this.coversPeriod,
    required this.ownTransfersLeftOut,
    required this.inMinor,
    required this.outMinor,
    required this.unexplainedInMinor,
    required this.unexplainedOutMinor,
  });

  /// The sum of [accounts], all in one currency, by the server's rule: several leave out the transfers between them.
  factory BankCurrencySum.of(List<BankAccountMovements> accounts) {
    final several = accounts.length > 1;
    int sum(int Function(BankAccountMovements a) of) => accounts.fold(0, (s, a) => s + of(a));
    return BankCurrencySum(
      currency: accounts.first.currency,
      accounts: accounts.length,
      coversPeriod: accounts.every((a) => a.coversPeriod),
      ownTransfersLeftOut: several,
      inMinor: sum((a) => a.figure(bankInflowsKpiId, added: several)),
      outMinor: sum((a) => a.figure(bankOutflowsKpiId, added: several)),
      unexplainedInMinor: sum((a) => a.unexplainedInMinor),
      unexplainedOutMinor: sum((a) => a.unexplainedOutMinor),
    );
  }

  final String currency;

  /// How many accounts were added.
  final int accounts;

  /// Whether the statements of every one of them cover every day of the months asked.
  final bool coversPeriod;

  /// Whether the transfers between own accounts are left out of both sides.
  final bool ownTransfersLeftOut;
  final int inMinor;
  final int outMinor;
  final int unexplainedInMinor;
  final int unexplainedOutMinor;

  /// The figure [moduleId] shows of the currency.
  int figure(String moduleId) => switch (moduleId) {
    bankInflowsKpiId => inMinor,
    bankOutflowsKpiId => outMinor,
    _ => unexplainedInMinor + unexplainedOutMinor,
  };
}

/// What `kpi_bank_movements` returned for the whole months
/// [fromMonth, toMonth], typed: one entry per account and currency.
class BankMovementsKpi {
  const BankMovementsKpi({
    required this.fromMonth,
    required this.toMonth,
    required this.accounts,
    required this.quality,
    required this.reasons,
    required this.computedAt,
    this.sums = const [],
  });

  final String fromMonth;
  final String toMonth;
  final List<BankAccountMovements> accounts;
  final Set<KpiQuality> quality;
  final List<String> reasons;
  final DateTime computedAt;

  /// One sum per currency; empty when there is no account, or several and a server that does not add them.
  final List<BankCurrencySum> sums;

  /// The one sum the figure is about; null with none, or with several
  /// currencies, which are never added.
  BankCurrencySum? get single => sums.length == 1 ? sums.single : null;
}

/// A calendar day, as the bank's statement names it.
DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// One account of the answer; null when an amount cannot travel exactly.
BankAccountMovements? _accountFromJson(Object? raw) {
  final r = JsonReader.of(raw, context: 'kpi_bank_movements account');
  final lines = r.integer('lines');
  if (lines < 0) throw const FormatException('Invalid bank line count');
  final amounts = [
    for (final key in const [
      'in_minor',
      'out_minor',
      'unexplained_in_minor',
      'unexplained_out_minor',
      'recorded_in_minor',
      'set_aside_in_minor',
      'set_aside_out_minor',
    ])
      exactMinor(r.raw(key)),
    // a server that does not add the accounts does not send these two
    exactMinor(r.raw('own_transfer_in_minor') ?? 0),
    exactMinor(r.raw('own_transfer_out_minor') ?? 0),
    // nor does a server without own money these
    exactMinor(r.raw('own_money_in_minor') ?? 0),
    exactMinor(r.raw('own_money_out_minor') ?? 0),
  ];
  if (amounts.contains(null)) return null;
  final a = amounts.cast<int>();
  return BankAccountMovements(
    account: r.string('account'),
    currency: r.string('currency'),
    firstDay: _day(r.dateTime('first_day')),
    lastDay: _day(r.dateTime('last_day')),
    coversPeriod: r.boolOr('covers_period', fallback: false),
    inMinor: a[0],
    outMinor: a[1],
    unexplainedInMinor: a[2],
    unexplainedOutMinor: a[3],
    recordedInMinor: a[4],
    setAsideInMinor: a[5],
    setAsideOutMinor: a[6],
    ownTransferInMinor: a[7],
    ownTransferOutMinor: a[8],
    ownMoneyInMinor: a[9],
    ownMoneyOutMinor: a[10],
    lines: lines,
  );
}

/// One sum of the answer; null when an amount cannot travel exactly.
BankCurrencySum? _sumFromJson(Object? raw) {
  final r = JsonReader.of(raw, context: 'kpi_bank_movements currency');
  final amounts = [
    for (final key in const ['in_minor', 'out_minor', 'unexplained_in_minor', 'unexplained_out_minor'])
      exactMinor(r.raw(key)),
  ];
  if (amounts.contains(null)) return null;
  return BankCurrencySum(
    currency: r.string('currency'),
    accounts: r.integer('accounts'),
    coversPeriod: r.boolOr('covers_period', fallback: false),
    ownTransfersLeftOut: r.boolOr('own_transfers_left_out', fallback: false),
    inMinor: amounts[0]!,
    outMinor: amounts[1]!,
    unexplainedInMinor: amounts[2]!,
    unexplainedOutMinor: amounts[3]!,
  );
}

/// Parses the RPC's jsonb. An amount that cannot travel exactly makes the
/// figures unavailable (`amount_not_exact`), never a rounded number.
BankMovementsKpi bankMovementsFromJson(Map<String, Object?> json) {
  final r = JsonReader(json, context: 'kpi_bank_movements');
  final read = [for (final a in r.list('accounts')) _accountFromJson(a)];
  // Without the server's sums only an account that stands alone has a figure: several would count the transfers
  // between them.
  final sums = r.raw('currencies') == null
      ? [if (read case [final one?]) BankCurrencySum.of([one])]
      : [for (final s in r.list('currencies')) _sumFromJson(s)];
  final inexact = read.contains(null) || sums.contains(null);
  return BankMovementsKpi(
    fromMonth: r.stringOr('from'),
    toMonth: r.stringOr('to'),
    accounts: inexact ? const [] : read.cast<BankAccountMovements>(),
    sums: inexact ? const [] : sums.cast<BankCurrencySum>(),
    quality: {
      for (final q in r.strings('quality'))
        kpiQualityOf(q) ?? KpiQuality.unavailable,
      if (inexact) KpiQuality.unavailable,
    },
    reasons: [...r.strings('reasons'), if (inexact) 'amount_not_exact'],
    computedAt: r.dateTime('computed_at'),
  );
}

/// One statement line as the figures read it: its booking day, its signed
/// amount, what is left of it once its payments are deducted, what of it is
/// the owner's own money, and its status by the server's name
/// (`bank_line_status`).
typedef BankLineFigure = ({
  DateTime booking,
  int amount,
  int left,
  String status,
  bool ownTransfer,
  int ownMoney,
});

/// Whether every day of [start, end] lies in one of [periods].
bool _covers(
  List<({DateTime from, DateTime to})> periods,
  DateTime start,
  DateTime end,
) {
  bool covered(DateTime d) =>
      periods.any((p) => !d.isBefore(_day(p.from)) && !d.isAfter(_day(p.to)));
  for (
    var d = start;
    !d.isAfter(end);
    d = DateTime.utc(d.year, d.month, d.day + 1)
  ) {
    if (!covered(d)) return false;
  }
  return true;
}

/// What the lines set aside as a transfer between own accounts moved in and out over [start, end].
({int inMinor, int outMinor}) _ownTransfers(Iterable<BankLineFigure> lines, DateTime start, DateTime end) {
  final own = [
    for (final l in lines)
      if (l.ownTransfer && l.status == 'set_aside' && !_day(l.booking).isBefore(start) && !_day(l.booking).isAfter(end))
        l.amount,
  ];
  return (
    inMinor: own.where((a) => a > 0).fold(0, (s, a) => s + a),
    outMinor: own.where((a) => a < 0).fold(0, (s, a) => s - a),
  );
}

/// One account over the days [start, end], by the rules of
/// `kpi_bank_movements`: a duplicate is no movement, a line open or to
/// review is unexplained (money out for what is left of it), a recorded
/// payment and a line set aside are counted and reported apart. [periods]
/// are the days its statements cover.
BankAccountMovements bankAccountOf({
  required String account,
  required String currency,
  required List<({DateTime from, DateTime to})> periods,
  required Iterable<BankLineFigure> lines,
  required DateTime start,
  required DateTime end,
}) {
  final covers = _covers(periods, start, end);
  var (inC, outC, unIn, unOut, recIn, asideIn, asideOut, ownIn, ownOut, n) = (
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
  );
  for (final l in lines) {
    final d = _day(l.booking);
    if (d.isBefore(start) || d.isAfter(end) || l.status == 'duplicate') {
      continue;
    }
    n++;
    final open = l.status == 'open' || l.status == 'review';
    final aside = l.status == 'set_aside';
    if (l.amount > 0) {
      inC += l.amount - l.ownMoney;
      ownIn += l.ownMoney;
      // what is free of a movement spread over several customers is recorded for nobody
      if (open || l.status == 'recorded' || l.status == 'pending') unIn += l.left;
      if (l.status == 'recorded') recIn += l.amount - l.left - l.ownMoney;
      if (aside) asideIn += l.amount;
    } else {
      outC -= l.amount + l.ownMoney;
      ownOut += l.ownMoney;
      if (open) unOut += l.left;
      if (aside) asideOut -= l.amount;
    }
  }
  final own = _ownTransfers(lines, start, end);
  DateTime first(DateTime a, DateTime b) => a.isBefore(b) ? a : b;
  DateTime last(DateTime a, DateTime b) => a.isAfter(b) ? a : b;
  return BankAccountMovements(
    account: account,
    currency: currency,
    firstDay: _day(periods.map((p) => p.from).reduce(first)),
    lastDay: _day(periods.map((p) => p.to).reduce(last)),
    coversPeriod: covers,
    inMinor: inC,
    outMinor: outC,
    unexplainedInMinor: unIn,
    unexplainedOutMinor: unOut,
    recordedInMinor: recIn,
    setAsideInMinor: asideIn,
    setAsideOutMinor: asideOut,
    ownTransferInMinor: own.inMinor,
    ownTransferOutMinor: own.outMinor,
    ownMoneyInMinor: ownIn,
    ownMoneyOutMinor: ownOut,
    lines: n,
  );
}

/// The answer over [accounts] for the whole months [fromMonth, toMonth],
/// worded as the server words it: no statement is unknown, a day no
/// statement covers is said, and a period not over yet is partial at [now].
BankMovementsKpi bankMovementsOver(
  String fromMonth,
  String toMonth,
  List<BankAccountMovements> accounts,
  DateTime now,
) {
  final open = toMonth.compareTo(yearMonth(now.year, now.month)) >= 0;
  final none = accounts.isEmpty;
  final currencies = {for (final a in accounts) a.currency}.toList()..sort();
  return BankMovementsKpi(
    fromMonth: fromMonth,
    toMonth: toMonth,
    accounts: accounts,
    sums: [
      for (final c in currencies) BankCurrencySum.of([for (final a in accounts) if (a.currency == c) a]),
    ],
    quality: {if (none) KpiQuality.unavailable, if (open) KpiQuality.partial},
    reasons: [
      if (none) 'no_statements',
      if (!none && accounts.any((a) => !a.coversPeriod)) 'coverage_partial',
      if (open) 'period_not_over',
    ],
    computedAt: now,
  );
}

/// Reads the bank figures. Every call is authorized there.
abstract interface class BankKpiRepository {
  /// The figures of the whole months [fromMonth, toMonth] (`YYYY-MM`).
  Future<BankMovementsKpi> movements(
    String workspaceId, {
    required String fromMonth,
    required String toMonth,
  });
}
