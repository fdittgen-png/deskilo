// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a changed group does to the items, by name and before it is saved: under each setting the items that cannot change, those
// that change and those that keep their own value. The sheet of a group shows it for many items, the form of an item for one.
import 'package:flutter/material.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/rate_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/presentation/standalone/line_unit_text.dart';
import '../domain/item_groups.dart';
import 'item_group_text.dart';

/// How many items of one setting are listed before the others fold in.
const _foldedRows = 5;

const _factorNum = '_factor_num', _factorDen = '_factor_den';

/// The setting a line stands under: the two halves of a factor are one number and one setting.
String _shownParameter(String parameter) => parameter.endsWith(_factorDen) ? parameter.replaceFirst(_factorDen, _factorNum) : parameter;

/// The [value] of [parameter] in a preview as a person reads it. An id or a unit arrives with its name; one without a name is
/// said to be set, never shown as an id.
String itemGroupPreviewValueText(AppLocalizations l10n, AppFormat format, String parameter, Object? value) => switch ((ItemGroupParam.of(parameter), value)) {
  (_, {'code': final String code}) => lineUnitName(l10n, code: code, label: (value! as Map)['name'] as String?),
  (_, {'name': final String name, 'percent': final num percent}) => '$name (${ratePercentText(percent, locale: l10n.localeName)})',
  (_, {'name': final String name}) => name,
  (ItemGroupParam.tillCategory, _?) || (_, Map()) => l10n.itemGroupSet,
  (ItemGroupParam.depositMinor, final num minor) => format.money(minor.toInt()),
  (_, final num cents) when parameter == groupParamSalePrice => format.money(cents.toInt()),
  (ItemGroupParam.inventoryUnit, final String code) => lineUnitName(l10n, code: code),
  (_, final String code) when const {groupParamPurchaseUnit, groupParamSaleUnit, groupParamReceiveUnit}.contains(parameter) => lineUnitName(l10n, code: code),
  _ => itemGroupValueText(l10n, parameter, value),
};

/// One line of a preview in words; [subject] is the item, or the setting where only one item is meant.
String itemGroupPreviewRowText(AppLocalizations l10n, AppFormat format, GroupPreviewRow row, String subject) {
  String of(Object? value) => itemGroupPreviewValueText(l10n, format, row.parameter, value);
  return switch (row.effect) {
    ItemGroupEffect.cannot => l10n.itemGroupRowCannot(subject, itemGroupReasonText(l10n, row.reason ?? '')),
    ItemGroupEffect.changes when row.hidden => l10n.itemGroupRowChangesHidden(subject),
    ItemGroupEffect.changes => l10n.labelWithValue(subject, '${of(row.oldValue)} → ${of(row.newValue)}'),
    ItemGroupEffect.keepsOwn when row.hidden => l10n.itemGroupRowKeepsHidden(subject),
    ItemGroupEffect.keepsOwn => l10n.itemGroupRowKeeps(subject, of(row.oldValue)),
  };
}

/// The lines of [rows] that a person reads: of a factor, whose halves say the same, only one.
List<GroupPreviewRow> itemGroupShownRows(List<GroupPreviewRow> rows) {
  final seen = <(String, String)>{};
  return [for (final r in rows) if (seen.add((r.itemId, _shownParameter(r.parameter)))) r];
}

/// What the change of a group would reach: a line of counts per setting and under it the items by name.
class ItemGroupPreviewCard extends StatelessWidget {
  const ItemGroupPreviewCard({required this.preview, super.key});

  final GroupSaved preview;

  /// The settings to show: the second half of a factor only where the first one reaches nobody.
  Iterable<MapEntry<String, GroupImpact>> get _settings => preview.impact.entries.where((e) {
    final first = preview.impact[_shownParameter(e.key)];
    return first == null || identical(first, e.value) || first.affected + first.keptOwn + first.skipped == 0;
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Card(
      key: const ValueKey('item-group-preview'),
      margin: const EdgeInsets.only(top: AppSpacing.md),
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.itemGroupPreviewTitle, style: Theme.of(context).textTheme.titleSmall),
            const FormGap.small(),
            if (preview.impact.isEmpty) Text(l10n.itemGroupPreviewNothing),
            for (final e in _settings) ...[
              Text(
                l10n.itemGroupPreviewLine(itemGroupParamLabel(l10n, e.key), e.value.affected, e.value.keptOwn, e.value.skipped),
                key: ValueKey('item-group-preview-${e.key}'),
              ),
              _ItemRows(
                key: ValueKey('item-group-rows-${e.key}'),
                parameter: e.key,
                rows: [for (final r in preview.rows) if (r.parameter == e.key) r],
                reached: e.value.affected + e.value.keptOwn + e.value.skipped,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The items of one setting: the first ones, a button for the others, and how many the server did not name.
class _ItemRows extends StatefulWidget {
  const _ItemRows({required this.parameter, required this.rows, required this.reached, super.key});

  final String parameter;
  final List<GroupPreviewRow> rows;

  /// How many items the setting concerns, named or not.
  final int reached;

  @override
  State<_ItemRows> createState() => _ItemRowsState();
}

/// Remembers whether the list was opened.
class _ItemRowsState extends State<_ItemRows> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, format = appFormatOf(context);
    final rows = widget.rows, unnamed = widget.reached - rows.length;
    if (widget.reached == 0) return const SizedBox.shrink();
    final style = Theme.of(context).textTheme.bodySmall;
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: AppSpacing.md, bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final r in _open ? rows : rows.take(_foldedRows)) Text(itemGroupPreviewRowText(l10n, format, r, r.item ?? l10n.itemGroupItemUnnamed), style: style),
          if (!_open && rows.length > _foldedRows)
            TextButton(
              key: ValueKey('item-group-rows-all-${widget.parameter}'),
              onPressed: () => setState(() => _open = true),
              child: Text(l10n.itemGroupRowsShowAll(rows.length)),
            ),
          if (unnamed > 0) Text(l10n.itemGroupRowsMore(unnamed), style: style),
        ],
      ),
    );
  }
}
