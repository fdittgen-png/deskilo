// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3294 — how the customer figures read: the share and its two sides, what
// the period cannot know, the rows of the table by name (a cohort, a
// reminder level, a month, a customer or only its rank), and how each is
// computed.
import 'dart:math' show min;

import 'package:intl/intl.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_result.dart';
import '../../domain/kpi_customers.dart';
import 'bi_module_section.dart';
import 'bi_notes.dart';
import 'bi_overview_views.dart' show biCountCell;

CustomerQualityKpi? _kpi(BiMeasure m) => m.detail as CustomerQualityKpi?;

/// What changes the meaning of a customer figure, the weightiest first.
List<String> _meaning(BiMeasure m, AppLocalizations l10n) => biMeaning(
  m,
  l10n,
  dash: [
    if (m.reasons.contains('dunning_off')) l10n.biCustomerDunningOff,
    if (m.reasons.contains('nothing_to_share')) l10n.biCustomerNothingToShare,
  ],
  leftOut: [if (m.reasons.contains('net_not_proven')) l10n.biCustomerNetNotProven],
);

String _cohortName(PaymentCohort c, AppLocalizations l10n) => switch (c) {
  PaymentCohort.onTime => l10n.biCustomerCohortOnTime,
  PaymentCohort.late => l10n.biCustomerCohortLate,
  PaymentCohort.undated => l10n.biCustomerCohortUndated,
  PaymentCohort.partial => l10n.biCustomerCohortPartial,
  PaymentCohort.open => l10n.biCustomerCohortOpen,
  PaymentCohort.held => l10n.biCustomerCohortHeld,
  PaymentCohort.writtenOff => l10n.biCustomerCohortWrittenOff,
  PaymentCohort.unknownDue => l10n.biCustomerCohortUnknownDue,
};

/// The name of a customer row: the name when the server sent it, its rank
/// otherwise.
String _customerRowName(BiRow row, BiMeasure m, AppLocalizations l10n) {
  final rank = int.tryParse(row.key.replaceFirst('rank-', ''));
  final named = _kpi(m)?.customers.where((c) => c.rank == rank).firstOrNull;
  return named?.name ?? l10n.biCustomerRank('${rank ?? row.key}');
}

/// The customer modules' views (#3294).
final customerModuleViews = <String, BiModuleView>{
  'customers.payment_behaviour': BiModuleView(
    title: (l10n) => l10n.biCustomerPaymentTitle,
    value: biPercentCell,
    basis: (m, l10n, locale) => switch (_kpi(m)) {
      final k? => l10n.biCustomerPaymentBasis(
        '${k.onTimeCount}',
        k.completedCount,
      ),
      null => '',
    },
    note: (m, l10n, locale) => _meaning(m, l10n).firstOrNull,
    counted: (m, l10n, locale) => _meaning(m, l10n).skip(1).toList(),
    details: (m, l10n, format) => switch (_kpi(m)) {
      final k? => [
        l10n.biCustomerPaymentDefinition,
        if (k.medianDays != null)
          l10n.biCustomerDelay(
            '${k.medianDays}',
            '${k.p90Days}',
            switch (k.weightedDays) {
              final w? => NumberFormat.decimalPattern(format.locale).format(w),
              null => '—',
            },
          ),
        for (final c in PaymentCohort.values)
          if (k.cohorts[c] case final f? when f.count > 0)
            l10n.biCustomerCohortLine(
              _cohortName(c, l10n),
              f.count,
              biMoneyCell(f.minor, format.locale, k.currency),
            ),
      ],
      null => const [],
    },
    rowLabel: (row, l10n, locale) => switch (PaymentCohort.values
        .where((c) => c.wire == row.key)
        .firstOrNull) {
      final c? => _cohortName(c, l10n),
      null => null,
    },
  ),
  'customers.dunning_load': BiModuleView(
    title: (l10n) => l10n.biCustomerDunningTitle,
    value: biCountCell,
    basis: (m, l10n, locale) => switch (_kpi(m)?.dunning) {
      final d? => l10n.biCustomerDunningBasis(
        d.reminders,
        '${d.remindedInvoices}',
        d.dueInvoices,
      ),
      null => '',
    },
    note: (m, l10n, locale) => _meaning(m, l10n).firstOrNull,
    counted: (m, l10n, locale) => _meaning(m, l10n).skip(1).toList(),
    details: (m, l10n, format) => switch (_kpi(m)) {
      final k? => [
        l10n.biCustomerDunningDefinition,
        if (k.dunning case final d? when d.remindedInvoices > 0)
          l10n.biCustomerPaidAfterReminder(
            '${d.paidAfterReminder}',
            d.remindedInvoices,
          ),
      ],
      null => const [],
    },
    rowLabel: (row, l10n, locale) =>
        l10n.biCustomerDunningLevel(row.key.replaceFirst('level-', '')),
  ),
  'customers.credit_and_writeoff': BiModuleView(
    title: (l10n) => l10n.biCustomerCreditTitle,
    value: biMoneyCell,
    basis: (m, l10n, locale) => m.unknown ? '' : switch (_kpi(m)) {
      final k? => l10n.biCustomerCreditBasis(
        biMoneyCell(k.creditedMinor, locale, k.currency),
        l10n.biCountCreditNotes(k.creditNotes),
        biMoneyCell(k.writtenOffMinor, locale, k.currency),
        l10n.biCountInvoices(k.writeOffs),
      ),
      null => '',
    },
    note: (m, l10n, locale) => _meaning(m, l10n).firstOrNull,
    counted: (m, l10n, locale) => _meaning(m, l10n).skip(1).toList(),
    details: (m, l10n, format) => [l10n.biCustomerCreditDefinition],
    rowLabel: (row, l10n, locale) => switch (DateTime.tryParse(
      '${row.key}-01',
    )) {
      final d? => DateFormat.yMMMM(locale).format(d),
      null => null,
    },
  ),
  'customers.concentration': BiModuleView(
    title: (l10n) => l10n.biCustomerConcentrationTitle,
    value: biPercentCell,
    basis: (m, l10n, locale) => m.unknown ? '' : switch (_kpi(m)) {
      final k? => l10n.biCustomerConcentrationBasis(
        // #5002 -- never more of the largest than there are customers
        '${k.topCount < k.customerCount ? k.topCount : k.customerCount}',
        l10n.biCountCustomers(k.customerCount),
        biMoneyCell(k.topNetMinor, locale, k.currency),
        biMoneyCell(k.netMinor, locale, k.currency),
      ),
      null => '',
    },
    note: (m, l10n, locale) => _meaning(m, l10n).firstOrNull,
    counted: (m, l10n, locale) => [
      ..._meaning(m, l10n).skip(1),
      if (_kpi(m) case final k? when !k.namesVisible)
        l10n.biCustomerNamesHidden,
    ],
    details: (m, l10n, format) => switch (_kpi(m)) {
      final k? => [
        l10n.biCustomerConcentrationDefinition,
        if (!m.unknown) ...[
          l10n.biCustomerConcentrationOpen(
            // never more of the largest than there are debtors
            min(k.topCount, k.debtorCount),
            k.debtorCount,
            biMoneyCell(k.topOpenMinor, format.locale, k.currency),
            biMoneyCell(k.openMinor, format.locale, k.currency),
          ),
          for (final d in k.debtors)
            l10n.biCustomerDebtorLine(
              d.name ?? l10n.biCustomerRank('${d.rank}'),
              biMoneyCell(d.minor, format.locale, k.currency),
            ),
        ],
      ],
      null => const [],
    },
    rowLabel: (row, l10n, locale) => _customerRowName(row, row.current, l10n),
  ),
};
