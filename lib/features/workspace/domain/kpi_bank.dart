// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What entered and left each bank account, and how much of it nobody has
// explained yet, on the KPI contract (#1918). The SERVER computes it
// (`kpi_bank_movements`) from the imported statement lines, each placed by
// the bank's booking day and classified by where the line stands
// (`bank_line_status`); this layer names what it returns.
//
//   * an account is answered in its own currency and never added to
//     another account or currency: a figure exists for one account only;
//   * a duplicate line is no movement; a line set aside and a customer's
//     payment recorded without its invoice are counted and reported apart;
//   * a line is unexplained while it is open or to review, for what is left
//     of it (money out partly mapped to payments counts the rest);
//   * a transfer between two own accounts is in both of them.
//
// Pure Dart: no Flutter, no l10n.
library;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'kpi_contract.dart';

export 'kpi_contract.dart';

const _bankTimeBasis =
    'the day the bank booked each statement line, whole months [from, to]; '
    'per account and currency, never added across them';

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
  dimensions: ['account'],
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
  dimensions: ['account'],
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
  dimensions: ['account'],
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

  /// What nobody has explained yet, in and out together.
  int get unexplainedMinor => unexplainedInMinor + unexplainedOutMinor;

  /// The figure [moduleId] shows of this account.
  int figure(String moduleId) => switch (moduleId) {
    bankInflowsKpiId => inMinor,
    bankOutflowsKpiId => outMinor,
    _ => unexplainedMinor,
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
  });

  final String fromMonth;
  final String toMonth;
  final List<BankAccountMovements> accounts;
  final Set<KpiQuality> quality;
  final List<String> reasons;
  final DateTime computedAt;

  /// The one account the figure is about; null with none or several, whose
  /// amounts are never added.
  BankAccountMovements? get single =>
      accounts.length == 1 ? accounts.single : null;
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
    lines: lines,
  );
}

/// Parses the RPC's jsonb. An amount that cannot travel exactly makes the
/// figures unavailable (`amount_not_exact`), never a rounded number.
BankMovementsKpi bankMovementsFromJson(Map<String, Object?> json) {
  final r = JsonReader(json, context: 'kpi_bank_movements');
  final read = [for (final a in r.list('accounts')) _accountFromJson(a)];
  final inexact = read.contains(null);
  return BankMovementsKpi(
    fromMonth: r.stringOr('from'),
    toMonth: r.stringOr('to'),
    accounts: inexact ? const [] : read.cast<BankAccountMovements>(),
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
/// amount, what is left of money out once its payments are deducted, and
/// its status by the server's name (`bank_line_status`).
typedef BankLineFigure = ({
  DateTime booking,
  int amount,
  int left,
  String status,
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
  var (inC, outC, unIn, unOut, recIn, asideIn, asideOut, n) = (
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
      inC += l.amount;
      if (open) unIn += l.amount;
      if (l.status == 'recorded') recIn += l.amount;
      if (aside) asideIn += l.amount;
    } else {
      outC -= l.amount;
      if (open) unOut += l.left;
      if (aside) asideOut -= l.amount;
    }
  }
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
  return BankMovementsKpi(
    fromMonth: fromMonth,
    toMonth: toMonth,
    accounts: accounts,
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
