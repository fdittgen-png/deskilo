// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The dimensions of the business (colour, size) with their values, over whatever asks for a variant.
import 'package:flutter/material.dart';

import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/loading_view.dart';
import '../../../l10n/app_localizations.dart';
import '../application/stock_reads.dart';
import '../domain/stock_config.dart';
import '../domain/stock_config_commands.dart';
import '../domain/stock_variants.dart';
import 'stock_config_text.dart';

/// The dimensions of the business: each opens its editor; one is added from
/// the button.
Future<void> showStockDimensions(
  BuildContext context,
  StockConfigCommands commands, {
  required String workspaceId,
}) => showTask<void>(
  context,
  size: TaskSize.standard,
  builder: (_) => _DimensionsSheet(commands: commands, workspaceId: workspaceId),
);

class _DimensionsSheet extends StatefulWidget {
  const _DimensionsSheet({required this.commands, required this.workspaceId});

  final StockConfigCommands commands;
  final String workspaceId;

  @override
  State<_DimensionsSheet> createState() => _DimensionsSheetState();
}

class _DimensionsSheetState extends State<_DimensionsSheet> {
  late Future<List<StockDimension>> _dimensions = StockReads(widget.commands).dimensions(widget.workspaceId);

  Future<void> _edit(StockDimension? dimension) async {
    final saved = await _showDimensionEditor(context, widget.commands, workspaceId: widget.workspaceId, dimension: dimension);
    if (saved && mounted) {
      setState(() {
        _dimensions = StockReads(widget.commands).dimensions(widget.workspaceId);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: FutureBuilder<List<StockDimension>>(
          future: _dimensions,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Text(l10n.stockReadFailed, key: const ValueKey('stock-dimensions-failed'));
            }
            final all = snapshot.data;
            if (all == null) return const LoadingView();
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.stockDimensionsTitle, style: Theme.of(context).textTheme.titleMedium),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final d in all)
                        ListTile(
                          key: ValueKey('stock-dimension-${d.id}'),
                          title: Text(
                            d.name,
                            style: d.active ? null : const TextStyle(decoration: TextDecoration.lineThrough),
                          ),
                          subtitle: Text(d.values.where((v) => v.active).map((v) => v.label).join(', ')),
                          onTap: () => _edit(d),
                        ),
                    ],
                  ),
                ),
                TextButton.icon(
                  key: const ValueKey('stock-dimension-add'),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.stockDimensionAdd),
                  onPressed: () => _edit(null),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

Future<bool> _showDimensionEditor(
  BuildContext context,
  StockConfigCommands commands, {
  required String workspaceId,
  required StockDimension? dimension,
}) {
  final l10n = context.l10n;
  final draft = _DimensionDraft(dimension);
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.stockDimensionsTitle,
      submitLabel: l10n.stockEditSave,
      submitKey: const ValueKey('stock-dimension-save'),
      onDispose: draft.dispose,
      validate: () => draft.validate(l10n),
      onSubmit: () => draft.save(l10n, commands, workspaceId),
      builder: draft.build,
    ),
  );
}

class _ValueRow {
  _ValueRow({required this.id, required String label, required this.active}) : label = TextEditingController(text: label);

  final String? id;
  final TextEditingController label;
  bool active;
}

class _DimensionDraft {
  _DimensionDraft(this.dimension)
    : name = TextEditingController(text: dimension?.name ?? ''),
      active = dimension?.active ?? true,
      values = [for (final v in dimension?.values ?? const <StockDimensionValue>[]) _ValueRow(id: v.id, label: v.label, active: v.active)];

  final StockDimension? dimension;
  final TextEditingController name;
  final List<_ValueRow> values;
  bool active;

  /// One per editor: a retry of the same save answers once.
  final String requestId = newRequestId();

  void dispose() {
    name.dispose();
    for (final v in values) {
      v.label.dispose();
    }
  }

  FieldErrors validate(AppLocalizations l10n) {
    final errors = <String, StockRefusal>{};
    if (name.text.trim().isEmpty || name.text.trim().length > 60) errors['name'] = StockRefusal.nameMalformed;
    final seen = <String>{};
    for (var i = 0; i < values.length; i++) {
      final label = values[i].label.text.trim();
      if (label.isEmpty || label.length > 60) {
        errors['values[$i].label'] = StockRefusal.nameMalformed;
      } else if (!seen.add(label)) {
        errors['values[$i].label'] = StockRefusal.nameDuplicate;
      }
    }
    return {for (final e in errors.entries) e.key: stockRefusalText(l10n, e.value)};
  }

  Future<String?> save(AppLocalizations l10n, StockConfigCommands commands, String workspaceId) async {
    return guardSave(
      domain: 'stock',
      message: 'a dimension was not saved',
      requestId: requestId,
      action: () async {
        await commands.saveDimension(
          workspaceId,
          dimension: StockDimension(
            id: dimension?.id ?? '',
            revision: dimension?.revision ?? 0,
            name: name.text.trim(),
            active: active,
            values: [
              for (final v in values) StockDimensionValue(id: v.id, label: v.label.text.trim(), active: v.active),
            ],
          ),
          requestId: requestId,
          dimensionId: dimension?.id,
          expectedRevision: dimension?.revision,
        );
      },
      problem: (e) => stockProblemText(l10n, e),
    );
  }

  List<Widget> build(BuildContext context, VoidCallback refresh) {
    final l10n = context.l10n;
    return [
      AppTextField(
        key: const ValueKey('stock-dimension-name'),
        controller: name,
        fieldKey: 'name',
        label: l10n.stockDimensionName,
      ),
      const FormGap(),
      for (var i = 0; i < values.length; i++)
        Row(
          children: [
            Expanded(
              child: AppTextField(
                key: ValueKey('stock-dimension-value-$i'),
                controller: values[i].label,
                fieldKey: 'values[$i].label',
                label: l10n.stockDimensionValue,
              ),
            ),
            IconButton(
              key: ValueKey('stock-dimension-value-$i-remove'),
              tooltip: l10n.stockEditRemove,
              icon: const Icon(Icons.delete_outline),
              onPressed: () {
                values.removeAt(i).label.dispose();
                refresh();
              },
            ),
          ],
        ),
      TextButton.icon(
        key: const ValueKey('stock-dimension-add-value'),
        icon: const Icon(Icons.add),
        label: Text(l10n.stockDimensionAddValue),
        onPressed: () {
          values.add(_ValueRow(id: null, label: '', active: true));
          refresh();
        },
      ),
      AppSwitchRow(
        key: const ValueKey('stock-dimension-active'),
        title: l10n.stockPlaceActive,
        value: active,
        onChanged: (v) {
          active = v;
          refresh();
        },
      ),
    ];
  }
}
