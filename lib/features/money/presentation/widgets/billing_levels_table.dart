// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4689 -- the subscription levels of the pricing page as a table: the suggested levels (each offered or not) and the
// business's own, one level changed in a task beside the table and a new one added in a task of its own. What a task
// changes is a draft until the page's one Save (#3072).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/records_in_section.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../domain/subscription_levels.dart';

/// A level of the table: its percent, whether it is one of the suggested ones, and whether members are offered it.
typedef LevelRow = ({int pct, bool suggested, bool offered});

/// The suggested levels and the business's own, in order of their percent.
List<LevelRow> levelRows(Set<int> enabledPresets, List<int> extraLevels) => [
  for (final p in SubscriptionLevels.presets) (pct: p, suggested: true, offered: enabledPresets.contains(p)),
  for (final e in extraLevels) (pct: e, suggested: false, offered: true),
]..sort((a, b) => a.pct.compareTo(b.pct));

/// The levels as a table; a row opens its task ([onOpen]).
class BillingLevelsTable extends StatelessWidget {
  const BillingLevelsTable({super.key, required this.rows, required this.onOpen});

  final List<LevelRow> rows;
  final ValueChanged<LevelRow> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    String kind(LevelRow r) => r.suggested ? l10n.billingLevelSuggested : l10n.billingLevelOwn;
    String offered(LevelRow r) => r.offered ? l10n.billingLevelOffered : l10n.billingLevelNotOffered;
    return RecordsInSection(
      rows: rows.length,
      table: RecordsTable<LevelRow>(
        tableId: 'billing-levels',
        rows: rows,
        keyOf: (r) => '${r.pct}',
        searchText: (r) => '${r.pct} ${kind(r)} ${offered(r)}',
        onOpen: onOpen,
        empty: const SizedBox.shrink(),
        initialQuery: const RecordsQuery(sortColumn: 'level'),
        cardBuilder: (context, r) => ListTile(
          key: ValueKey('billing-level-${r.pct}'),
          contentPadding: EdgeInsets.zero,
          title: Text(format.ratePercent(r.pct)),
          subtitle: Text('${kind(r)} · ${offered(r)}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => onOpen(r),
        ),
        columns: [
          RecordColumn(
            id: 'level',
            label: l10n.billingLevels,
            flex: 2,
            hideable: false,
            numeric: true,
            sortKey: (r) => r.pct,
            cell: (_, r) => Text(format.ratePercent(r.pct), key: ValueKey('billing-level-${r.pct}')),
          ),
          RecordColumn(id: 'kind', label: l10n.billingLevelKind, flex: 3, cell: (_, r) => Text(kind(r))),
          RecordColumn(id: 'offered', label: l10n.billingLevelOffered, flex: 3, cell: (_, r) => Text(offered(r))),
        ],
      ),
    );
  }
}

/// One level beside the table: a suggested level is offered or not; the business's own is removed.
class BillingLevelTask extends StatefulWidget {
  const BillingLevelTask({super.key, required this.row, required this.onOffered, required this.onRemove});

  final LevelRow row;
  final ValueChanged<bool> onOffered;
  final VoidCallback onRemove;

  Future<void> open(BuildContext context) async =>
      showTask<bool>(context, size: TaskSize.standard, builder: (_) => this);

  @override
  State<BillingLevelTask> createState() => _BillingLevelTaskState();
}

class _BillingLevelTaskState extends State<BillingLevelTask> {
  late bool _offered = widget.row.offered;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final own = !widget.row.suggested;
    return AppFormSheet(
      title: l10n.billingLevelTitle(appFormatOf(context).ratePercent(widget.row.pct)),
      submitLabel: own ? l10n.billingRemoveLevel : l10n.billingBandApply,
      submitKey: const ValueKey('billing-level-apply'),
      validate: () => const {},
      onSubmit: () async {
        own ? widget.onRemove() : widget.onOffered(_offered);
        return null;
      },
      builder: (context, refresh) => [
        Text(l10n.billingBandApplyNote, style: Theme.of(context).textTheme.bodySmall),
        if (!own) ...[
          const FormGap(),
          SwitchListTile(
            key: const ValueKey('billing-level-offered'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.billingLevelOffered),
            value: _offered,
            onChanged: (v) {
              _offered = v;
              refresh();
            },
          ),
        ],
      ],
    );
  }
}

/// A level of the business's own, added beside the table; [listed] are the levels it may not repeat.
class BillingNewLevelTask extends StatefulWidget {
  const BillingNewLevelTask({super.key, required this.listed, required this.onAdd});

  final Set<int> listed;
  final ValueChanged<int> onAdd;

  Future<void> open(BuildContext context) async =>
      showTask<bool>(context, size: TaskSize.standard, builder: (_) => this);

  @override
  State<BillingNewLevelTask> createState() => _BillingNewLevelTaskState();
}

class _BillingNewLevelTaskState extends State<BillingNewLevelTask> {
  final _level = TextEditingController();

  @override
  void dispose() {
    _level.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppFormSheet(
      title: l10n.billingAddLevel,
      submitLabel: l10n.billingAddLevel,
      submitKey: const ValueKey('billing-add-level'),
      validate: () {
        final value = int.tryParse(_level.text.trim());
        // #4650 -- a value that is not a level is said under the field
        return {
          if (value == null || value < 1 || value > 100)
            'level': l10n.billingLevelRange
          else if (widget.listed.contains(value) && !SubscriptionLevels.presets.contains(value))
            'level': l10n.billingLevelListed,
        };
      },
      onSubmit: () async {
        widget.onAdd(int.parse(_level.text.trim()));
        return null;
      },
      builder: (context, refresh) => [
        Text(l10n.billingBandApplyNote, style: Theme.of(context).textTheme.bodySmall),
        const FormGap(),
        AppTextField(
          key: const ValueKey('billing-level-value'),
          controller: _level,
          fieldKey: 'level',
          label: l10n.billingLevelValue,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        ),
      ],
    );
  }
}
