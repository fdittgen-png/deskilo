// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1923 B — the one analysis toolbar of the Web-BI page. Every module
// reads the same context; an option no visible module can answer is
// shown disabled with its reason, never offered and then ignored.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_modules.dart';
import '../../domain/bi_query.dart';
import '../../domain/kpi_sessions.dart' show SessionKpiDimension;

/// The period's name: "Week 27, 2026 (Jun 29 – Jul 5)", "March 2026", "Q1 2026", "2026".
String biPeriodLabel(BiPeriod p, AppLocalizations l10n, String locale) =>
    switch (p.grain) {
      BiGrain.week => _weekLabel(p, l10n, locale),
      BiGrain.month => DateFormat.yMMMM(
        locale,
      ).format(DateTime(p.year, p.index)),
      BiGrain.quarter =>
        l10n.biQuarter('${p.index}', '${p.year}'),
      BiGrain.year => '${p.year}',
    };

/// The number of the week [p] with its first and last day: a number alone tells few people when it was.
String _weekLabel(BiPeriod p, AppLocalizations l10n, String locale) {
  final day = DateFormat.MMMd(locale);
  final last = p.firstDay.add(const Duration(days: DateTime.daysPerWeek - 1));
  return l10n.biWeek('${p.index}', '${p.year}', day.format(p.firstDay), day.format(last));
}

/// The name of the grouping [dimension] in the reader's language.
String biDimensionName(AppLocalizations l10n, String dimension) =>
    switch (SessionKpiDimension.values.asNameMap()[dimension]) {
      SessionKpiDimension.service => l10n.houseKindService,
      SessionKpiDimension.room => l10n.sessionTimetableRoom,
      SessionKpiDimension.weekday => l10n.biDimensionWeekday,
      SessionKpiDimension.hour => l10n.biDimensionHour,
      SessionKpiDimension.practitioner => l10n.biDimensionTeacher,
      null => dimension == BiDrill.levelParameter ? l10n.biDimensionLevel : dimension,
    };

/// The width below which the view switch shows icons only (see _viewSwitch).
// content-fit: the view switch shows its labels only where they fit
const double _viewSwitchLabelledWidth = 420;

class BiToolbar extends StatelessWidget {
  const BiToolbar({
    super.key,
    required this.query,
    required this.modules,
    required this.today,
    required this.onChanged,
    this.cardTitle,
    this.showsPeople = false,
  });

  final BiQueryContext query;

  /// Whether the reader may see people: only then is the grouping by teacher offered.
  final bool showsPeople;

  /// The modules on the page: an option none of them supports is
  /// disabled with its reason.
  final List<BiModule> modules;

  /// The workspace date relative periods resolve against.
  final DateTime today;
  final ValueChanged<BiQueryContext> onChanged;

  /// A module's display name, for the analyses dialog.
  final String Function(String moduleId)? cardTitle;

  /// A choice of a field: its value, its words (with the reason when no
  /// module on the page offers it) and whether one does.
  (T, String, bool) _item<T>(
    BuildContext context,
    T value,
    String label, {
    required bool supported,
  }) => (
    value,
    supported ? label : context.l10n.titleDashDetail(label, context.l10n.biNotOffered),
    supported,
  );

  Widget _field<T>({
    required String fieldKey,
    required String label,
    required T value,
    required List<(T, String, bool)> items,
    required ValueChanged<T> onSelected,
    bool enabled = true,
  }) => SizedBox(
    width: 200,
    // The value is the address's, so Back and a reload show what is asked,
    // never a field's stale selection.
    child: AppDropdownField<T>(
      key: ValueKey('bi-$fieldKey'),
      label: label,
      value: value,
      items: [for (final (v, text, _) in items) (v, text)],
      isEnabled: (v) => items.any((i) => i.$1 == v && i.$3),
      onChanged: enabled
          ? (v) {
              if (v != null && v != value) onSelected(v);
            }
          : null,
    ),
  );

  Widget _stepper(
    BuildContext context,
    String keyName,
    BiPeriod p,
    ValueChanged<int> shift,
  ) {
    final l10n = context.l10n;
    final locale = appFormatOf(context).locale;
    final material = MaterialLocalizations.of(context);
    return Row(

      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: ValueKey('bi-$keyName-previous'),
          tooltip: material.previousPageTooltip,
          icon: const Icon(Icons.chevron_left),
          onPressed: () => shift(-1),
        ),
        // A long period name or large text wraps between the arrows.
        Flexible(
          child: Text(
            biPeriodLabel(p, l10n, locale),
            key: ValueKey('bi-$keyName-label'),
          ),
        ),
        IconButton(
          key: ValueKey('bi-$keyName-next'),
          tooltip: material.nextPageTooltip,
          icon: const Icon(Icons.chevron_right),
          onPressed: () => shift(1),
        ),
      ],
    );
  }

  Future<void> _chooseCards(BuildContext context) async {
    final chosen = await showAppDialog<({List<String> cards, bool standard})>(
      context: context,
      builder: (_) => _CardsDialog(
        modules: modules,
        shown: query.cards.isEmpty
            ? [for (final m in modules) m.id]
            : [
                for (final c in query.cards)
                  if (modules.any((m) => m.id == c)) c,
              ],
        title: cardTitle,
      ),
    );
    if (chosen == null) return;
    // "Back to the standard" (#4340): the standard order, the personal default cleared.
    if (chosen.standard) {
      onChanged(query.copyWith(cards: const []));
      return;
    }
    if (chosen.cards.isEmpty) return;
    final all = [for (final m in modules) m.id];
    // Every analysis in the standard order is the standard.
    final standard =
        chosen.cards.length == all.length &&
        [for (var i = 0; i < all.length; i++) all[i] == chosen.cards[i]].every((same) => same);
    onChanged(query.copyWith(cards: standard ? const [] : chosen.cards));
  }

  /// Three labelled segments need about 420 dp; on a phone the labels broke
  /// inside a word ("Graphiqu" / "e"). Below that width each segment keeps
  /// its icon and says its name as the tooltip, which a screen reader reads.
  Widget _viewSwitch(AppLocalizations l10n) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < _viewSwitchLabelledWidth;
        ButtonSegment<BiView> segment(BiView v, IconData icon, String name) =>
            ButtonSegment(
              value: v,
              icon: Icon(icon),
              label: compact ? null : Text(name),
              tooltip: compact ? name : null,
            );
        return SegmentedButton<BiView>(
          key: const ValueKey('bi-view'),
          showSelectedIcon: !compact,
          segments: [
            segment(
              BiView.dashboard,
              Icons.space_dashboard_outlined,
              l10n.biViewDashboard,
            ),
            segment(BiView.table, Icons.table_rows_outlined, l10n.biViewTable),
            segment(BiView.chart, Icons.bar_chart, l10n.biViewChart),
          ],
          selected: {query.view},
          onSelectionChanged: (v) => onChanged(query.copyWith(view: v.first)),
        );
      },
    );
  }

  /// The groupings in the list: the level, those an analysis on the page answers, and the one the address asks for.
  Iterable<String> get _groupings => biDimensions.where(
    (d) =>
        d == BiDrill.levelParameter ||
        d == query.groupBy ||
        (modules.any((m) => m.groupings.contains(d)) && (d != biTeacherDimension || showsPeople)),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final current = query.current(today);

    final grouped = query.groupBy != null;
    final compared = query.compared(today);
    return Padding(
      padding: AppSpacing.mdAll,
      child: Wrap(
        key: const ValueKey('bi-toolbar'),
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _field<BiGrain>(
            fieldKey: 'grain',
            label: l10n.biGrain,
            value: query.grain,
            items: [
              for (final g in BiGrain.values)
                _item(context, g, switch (g) {
                  BiGrain.week => l10n.reserveWeekView,
                  BiGrain.month => l10n.reserveMonthView,
                  BiGrain.quarter => l10n.biGrainQuarter,
                  BiGrain.year => l10n.numberSequenceDateYear,
                }, supported: modules.any((m) => m.grains.contains(g))),
            ],
            onSelected: (g) => onChanged(query.copyWith(grain: g)),
          ),
          _stepper(
            context,
            'period',
            current,
            (by) => onChanged(
              query.copyWith(
                period: query.period.isRelative
                    ? BiPeriodRef.relative(query.period.offset! + by)
                    : BiPeriodRef.fixed(current.shift(by)),
              ),
            ),
          ),
          _field<BiComparison>(
            fieldKey: 'comparison',
            label: l10n.biCompare,
            value: query.comparison,
            items: [
              for (final c in BiComparison.values)
                _item(context, c, switch (c) {
                  BiComparison.none => l10n.biCompareNone,
                  BiComparison.previousPeriod =>
                    l10n.biComparePrevious,
                  BiComparison.previousYear =>
                    l10n.biComparePreviousYear,
                  BiComparison.custom =>
                    l10n.biCompareCustom,
                }, supported: modules.any((m) => m.comparisons.contains(c))),
            ],
            onSelected: (c) => onChanged(
              query.copyWith(
                comparison: c,
                comparedWith: c == BiComparison.custom
                    ? current.shift(-1)
                    : null,
              ),
            ),
          ),
          if (query.comparison == BiComparison.custom && compared != null)
            _stepper(
              context,
              'compared',
              compared,
              (by) =>
                  onChanged(query.copyWith(comparedWith: compared.shift(by))),
            ),
          _field<String>(
            fieldKey: 'group',
            label: l10n.biGroupBy,
            value: query.groupBy ?? '',
            items: [
              _item(context, '', l10n.biGroupNone, supported: true),
              for (final d in _groupings)
                _item(context, 
                  d,
                  biDimensionName(l10n, d),
                  supported: modules.any((m) => m.groupings.contains(d)),
                ),
            ],
            onSelected: (d) => onChanged(
              d.isEmpty
                  ? query.copyWith(clearGroupBy: true)
                  : query.copyWith(groupBy: d),
            ),
          ),
          _field<BiSort>(
            fieldKey: 'sort',
            label: grouped
                ? l10n.biSort
                : l10n.biSortUngrouped,
            value: query.sort,
            enabled: grouped,
            items: [
              for (final s in BiSort.values)
                _item(context, s, switch (s) {
                  BiSort.natural => l10n.biSortNatural,
                  BiSort.valueDescending =>
                    l10n.biSortDescending,
                  BiSort.valueAscending =>
                    l10n.biSortAscending,
                }, supported: true),
            ],
            onSelected: (s) => onChanged(query.copyWith(sort: s)),
          ),
          if (modules.length > 1)
            OutlinedButton.icon(
              key: const ValueKey('bi-cards'),
              icon: const Icon(Icons.view_agenda_outlined),
              label: Text(l10n.biCards),
              onPressed: () => _chooseCards(context),
            ),
          _viewSwitch(l10n),
        ],
      ),
    );
  }
}

/// Which analyses the page shows, and in which order (#1923 C, #1924).
class _CardsDialog extends StatefulWidget {
  const _CardsDialog({
    required this.modules,
    required this.shown,
    required this.title,
  });

  final List<BiModule> modules;
  final List<String> shown;
  final String Function(String moduleId)? title;

  @override
  State<_CardsDialog> createState() => _CardsDialogState();
}

class _CardsDialogState extends State<_CardsDialog> {
  late final List<String> _order = [
    ...widget.shown,
    for (final m in widget.modules)
      if (!widget.shown.contains(m.id)) m.id,
  ];
  late final Set<String> _on = {...widget.shown};

  void _move(int i, int by) => setState(() {
    final id = _order.removeAt(i);
    _order.insert(i + by, id);
  });

  /// A drag ended: [from] now sits at [to] (already adjusted for the removed row).
  void _reorder(int from, int to) => setState(() {
    final id = _order.removeAt(from);
    _order.insert(to, id);
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final material = MaterialLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.biCards),
      content: SizedBox(
        width: 360,
        // A bounded list: the rows drag inside it and the dialog itself does not scroll.
        height: MediaQuery.sizeOf(context).height * 0.55,
        child: ReorderableListView.builder(
          key: const ValueKey('bi-cards-list'),
          buildDefaultDragHandles: false,
          shrinkWrap: true,
          itemCount: _order.length,
          onReorderItem: _reorder,
          itemBuilder: (context, i) {
            final id = _order[i];
            return CheckboxListTile(
              key: ValueKey('bi-card-$id'),
              value: _on.contains(id),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: Text(widget.title?.call(id) ?? id),
              onChanged: (v) => setState(() => v == true ? _on.add(id) : _on.remove(id)),
              secondary: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // the keyboard and screen-reader way to move a row
                  IconButton(
                    key: ValueKey('bi-card-up-$id'),
                    tooltip: l10n.spaceMoveUp,
                    icon: const Icon(Icons.arrow_upward),
                    onPressed: i == 0 ? null : () => _move(i, -1),
                  ),
                  IconButton(
                    key: ValueKey('bi-card-down-$id'),
                    tooltip: l10n.spaceMoveDown,
                    icon: const Icon(Icons.arrow_downward),
                    onPressed: i == _order.length - 1 ? null : () => _move(i, 1),
                  ),
                  // the visible handle: a drag starts here, on a 48 dp target
                  ReorderableDragStartListener(
                    index: i,
                    child: Semantics(
                      label: l10n.biCardsDragHandle,
                      child: SizedBox(
                        key: ValueKey('bi-card-handle-$id'),
                        width: 48,
                        height: 48,
                        child: const Icon(Icons.drag_handle),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('bi-cards-standard'),
          onPressed: () => Navigator.of(context).pop((cards: const <String>[], standard: true)),
          child: Text(l10n.biCardsStandard),
        ),
        TextButton(
          key: const ValueKey('bi-toolbar-dialog-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(material.cancelButtonLabel),
        ),
        TextButton(
          key: const ValueKey('bi-cards-ok'),
          // At least one analysis: an empty page is not a view.
          onPressed: _on.isEmpty
              ? null
              : () => Navigator.of(context).pop((
                  cards: [
                    for (final id in _order)
                      if (_on.contains(id)) id,
                  ],
                  standard: false,
                )),
          child: Text(material.okButtonLabel),
        ),
      ],
    );
  }
}
