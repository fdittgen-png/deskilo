// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What my finances are narrowed by, in the two lines every page of Me has under its name: the views they are one of, with
// the period and the kind of document at the end of the line; then what is owed, what was paid, my payments and the
// reminders, my own businesses, and the businesses and groups of the documents.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/me_kit/me_menu.dart';
import '../../../../core/ui/me_kit/me_narrow.dart';
import '../../../../core/ui/me_kit/me_source_chip.dart';
import '../../domain/finance_filter.dart';
import '../../domain/invoice_groups.dart';

/// What of my finances is shown. [businesses] is not my money: it is what my own businesses are owed.
enum FinancesShown { outstanding, paid, payments, reminders, businesses }

class FinancesNarrowing extends StatelessWidget {
  const FinancesNarrowing({
    super.key,
    required this.views,
    required this.shown,
    required this.offered,
    required this.onShown,
    required this.counts,
    required this.years,
    required this.filter,
    required this.onFilter,
    required this.workspaces,
    required this.tests,
    required this.groups,
    required this.group,
    required this.onGroup,
  });

  /// The choice among the views my finances are one of; null where they stand alone.
  final Widget? views;
  final FinancesShown shown;

  /// What there is to show, in order.
  final List<FinancesShown> offered;
  final ValueChanged<FinancesShown> onShown;

  /// How many there are of what waits for me.
  final Map<FinancesShown, int> counts;

  /// The years my documents were issued in, newest first.
  final List<int> years;
  final FinanceFilter filter;
  final ValueChanged<FinanceFilter> onFilter;

  /// The names of the businesses my documents come from by their ids, and which of them hold test data.
  final Map<String, String> workspaces;
  final Set<String> tests;
  final List<InvoiceGroup> groups;

  /// The chosen group's id; none when null.
  final String? group;
  final ValueChanged<String?> onGroup;

  /// Whether what is shown are documents or payments of mine, which these filters narrow.
  bool get _mine => shown != FinancesShown.businesses;

  @override
  Widget build(BuildContext context) {
    final views = this.views;
    final when = _mine && years.isNotEmpty ? [_period(context, named: true), _period(context, named: false)] : const <Widget>[];
    final line = _line(context);
    return views == null && when.isEmpty
        ? line
        : MeNarrowing(choice: views ?? when.first, end: views == null ? const [] : when, apart: true, line: line);
  }

  /// #2557 C4 — the year a document was issued in and what it is: what the documents' own facts support.
  Widget _period(BuildContext context, {required bool named}) {
    final l10n = context.l10n, year = filter.year, type = filter.type;
    String kind(FinanceDocType type) => switch (type) {
      FinanceDocType.all => l10n.financesTypeAll,
      FinanceDocType.invoice => l10n.invoicePdfTitle,
      FinanceDocType.creditNote => l10n.financesTypeCreditNote,
    };
    final holds = [
      if (year != null) '$year' else if (type == FinanceDocType.all) l10n.financesPeriodAll,
      if (type != FinanceDocType.all) kind(type),
    ].join(' · ');
    return MeMenuButton<FinanceFilter>(
      key: const ValueKey('finances-period'),
      tooltip: l10n.recordsFilter,
      icon: Icons.tune_rounded,
      // what holds is never left unsaid: only the sign of a page that shows everything stands without its words
      words: named || year != null || type != FinanceDocType.all ? holds : null,
      onSelected: onFilter,
      entries: [
        for (final at in [null, ...years])
          MeMenuEntry(
            key: ValueKey('finances-period-${at ?? 'all'}'),
            value: filter.copyWith(year: () => at),
            checked: year == at,
            child: Text(at == null ? l10n.financesPeriodAll : '$at'),
          ),
        for (final of in FinanceDocType.values)
          MeMenuEntry(
            key: ValueKey('finances-type-${of.name}'),
            value: filter.copyWith(type: of),
            checked: type == of,
            startsGroup: of == FinanceDocType.values.first,
            child: Text(kind(of)),
          ),
      ],
    );
  }

  Widget _line(BuildContext context) {
    final l10n = context.l10n, workspace = filter.workspaceId;
    String word(FinancesShown shown) => switch (shown) {
      FinancesShown.outstanding => l10n.financesOutstanding,
      FinancesShown.paid => l10n.financesPaid,
      FinancesShown.payments => l10n.invoicePdfPayments,
      FinancesShown.reminders => l10n.financesReminders,
      FinancesShown.businesses => l10n.myBusinessesFaceBusinesses,
    };
    // with one business there is nothing to choose, unless the page was opened for another
    final businesses = _mine && (workspaces.length > 1 || workspace != null);
    final chips = [
      for (final of in offered)
        MeSourceChip(
          chipKey: ValueKey('finances-tab-${of.name}'),
          label: switch (counts[of] ?? 0) {
            0 => word(of),
            final count => l10n.dotPair(word(of), '$count'),
          },
          selected: of == shown,
          onSelected: () => onShown(of),
        ),
      if (businesses) ...[
        const MeChipDivider(),
        ...MeBusinessLine.chipsOf(
          context,
          keys: 'finances-filter',
          businesses: workspaces,
          tests: tests,
          chosen: workspace,
          onChosen: (id) => onFilter(filter.copyWith(workspaceId: () => id)),
        ),
      ],
      if (_mine && groups.isNotEmpty) ...[
        const MeChipDivider(),
        for (final of in groups)
          MeSourceChip(
            chipKey: ValueKey('finances-group-filter-${of.id}'),
            label: of.name,
            icon: Icons.folder_outlined,
            selected: of.id == group,
            onSelected: () => onGroup(of.id == group ? null : of.id),
          ),
      ],
    ];
    return MeChipLine(
      key: const ValueKey('finances-tabs'),
      label: l10n.recordsFilter,
      chosen: MeBusinessLine.chosenOf(chips, keys: 'finances-filter'),
      chips: chips,
    );
  }
}
