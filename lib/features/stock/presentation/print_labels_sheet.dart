// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4523 (STK-17) -- Print labels, from the items: the person ticks the items, the copies of each (one by default) and
// the format of this print (by default the one most of the ticked items have, their own or their group's), sees the
// labels as they will print, and prints. A sheet format is made as a PDF and goes to the system print or share, as
// the place labels do; a tag goes to this device's till printer. Only what this device can print is offered: no tag
// without a till printer, and no tag wider than its roll. Items whose own format differs print in the one chosen
// here, and the sheet says so.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/money_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/loading_view.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/till_printer_settings.dart';
import '../../money/presentation/standalone/line_unit_text.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/item_labels.dart';
import '../domain/label_formats.dart';
import '../providers/stock_providers.dart';
import 'label_format_field.dart';
import 'label_preview.dart';
import 'label_printing.dart';
import 'stock_read_failed.dart';

/// Opens Print labels for [items] (the items the list shows, by id and name), [selected] ticked to begin with.
Future<void> showPrintLabels(
  BuildContext context, {
  required String workspaceId,
  required List<({String id, String name})> items,
  Set<String> selected = const {},
}) => showAppDialog<void>(
  context: context,
  builder: (_) => _PrintLabelsDialog(workspaceId: workspaceId, items: items, selected: selected),
);

/// What the dialog reads once: the items' labels and this device's printer.
typedef _Read = ({List<ItemLabelFacts> facts, TillPrinterSettings printer});

class _PrintLabelsDialog extends ConsumerStatefulWidget {
  const _PrintLabelsDialog({required this.workspaceId, required this.items, required this.selected});

  final String workspaceId;
  final List<({String id, String name})> items;
  final Set<String> selected;

  @override
  ConsumerState<_PrintLabelsDialog> createState() => _PrintLabelsDialogState();
}

class _PrintLabelsDialogState extends ConsumerState<_PrintLabelsDialog> {
  /// The copies of each ticked item; an item not in it is not printed.
  late final Map<String, int> _copies = {for (final id in widget.selected) id: 1};

  /// The format chosen for this print; null: the default of the ticked items.
  String? _format;
  bool _preview = false;
  bool _printing = false;

  late Future<_Read> _read = _load();

  /// Every change of the dialog's choices goes through here: one rebuild.
  void _edit(VoidCallback change) => setState(change);

  Future<_Read> _load() async {
    final ids = [for (final i in widget.items.take(_maxItems)) i.id];
    final facts = await ref.read(stockLabelsProvider).items(widget.workspaceId, ids);
    final printer = await readLabelPrinter(ref);
    return (facts: facts, printer: printer);
  }

  /// The most the server reads in one go.
  static const _maxItems = 500;

  List<ItemLabelFacts> _ticked(List<ItemLabelFacts> facts) => [
    for (final f in facts)
      if (_copies.containsKey(f.itemId)) f,
  ];

  /// The format of this print: the one chosen, else the one most ticked items name that this device prints, else the
  /// first it prints.
  LabelFormat _formatOf(List<ItemLabelFacts> ticked, List<LabelFormat> offered) {
    final chosen = offered.where((f) => f.id == _format).firstOrNull;
    if (chosen != null) return chosen;
    final counts = <String, int>{};
    for (final f in ticked) {
      if (f.format case final id? when offered.any((o) => o.id == id)) counts[id] = (counts[id] ?? 0) + 1;
    }
    final best = counts.entries.fold<MapEntry<String, int>?>(null, (a, e) => a == null || e.value > a.value ? e : a);
    return offered.firstWhere((f) => f.id == best?.key, orElse: () => offered.first);
  }

  MoneyFormat _money() => appFormatOf(context).moneyIn(ref.read(currentWorkspaceProvider).value?.currencyCode);

  /// What one item's label prints, every word and amount in the reader's language and the business's currency.
  PrintedLabel _labelOf(AppLocalizations l10n, MoneyFormat money, ItemLabelFacts f, LabelFormat format) {
    final unitPrice = f.unitPriceMinor;
    return PrintedLabel(
      name: f.name,
      price: f.priceMinor == null || money.unavailable ? '' : money.formatMinor(f.priceMinor!),
      unitPrice: unitPrice == null || money.unavailable || !format.prints(LabelField.unitPrice)
          ? ''
          : l10n.printLabelsPerUnit(money.formatMinor(unitPrice), lineUnitName(l10n, code: f.inventoryUnit)),
      barcode: format.prints(LabelField.barcode) ? f.barcode : null,
    );
  }

  List<PrintedLabel> _labels(AppLocalizations l10n, List<ItemLabelFacts> ticked, LabelFormat format) {
    final money = _money();
    return [
      for (final f in ticked)
        for (var i = 0; i < (_copies[f.itemId] ?? 0); i++) _labelOf(l10n, money, f, format),
    ];
  }

  Future<void> _print(List<PrintedLabel> labels, LabelFormat format, TillPrinterSettings printer) async {
    final sent = context.l10n.printLabelsTagsSent;
    _edit(() => _printing = true);
    try {
      await LabelPrint(context, ref).send(labels, format, printer, (
        fileName: 'deskilo-shelf-labels.pdf',
        sent: sent,
        again: () => unawaited(_print(labels, format, printer)),
      ));
    } finally {
      if (mounted) _edit(() => _printing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      key: const ValueKey('print-labels'),
      title: Row(
        children: [
          Expanded(child: Text(l10n.printLabelsAction)),
          HelpDot(l10n.printLabelsAction, anchor: MoneyHelpAnchor.moneyStockLabels),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: FutureBuilder<_Read>(
          future: _read,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return StockReadFailed(keyName: 'print-labels', error: snapshot.error!, onRetry: () => _edit(() => _read = _load()));
            }
            final read = snapshot.data;
            if (read == null) return const LoadingView();
            return SingleChildScrollView(child: _body(context, l10n, read));
          },
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('print-labels-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
        FutureBuilder<_Read>(
          future: _read,
          builder: (context, snapshot) {
            final read = snapshot.data;
            final ticked = read == null ? const <ItemLabelFacts>[] : _ticked(read.facts);
            final offered = read == null ? const <LabelFormat>[] : labelFormatsFor(labelDeviceOf(read.printer));
            final ready = read != null && ticked.isNotEmpty && offered.isNotEmpty && !_printing;
            return FilledButton(
              key: const ValueKey('print-labels-print'),
              onPressed: ready
                  ? () {
                      final format = _formatOf(ticked, offered);
                      unawaited(_print(_labels(l10n, ticked, format), format, read.printer));
                    }
                  : null,
              child: Text(l10n.printLabelsPrint),
            );
          },
        ),
      ],
    );
  }

  Widget _body(BuildContext context, AppLocalizations l10n, _Read read) {
    final device = labelDeviceOf(read.printer);
    final offered = labelFormatsFor(device);
    final ticked = _ticked(read.facts);
    final format = _formatOf(ticked, offered);
    final others = ticked.where((f) => f.format != null && f.format != format.id).length;
    final all = read.facts.isNotEmpty && read.facts.every((f) => _copies.containsKey(f.itemId));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.printLabelsItems, style: Theme.of(context).textTheme.titleSmall),
        CheckboxListTile(
          key: const ValueKey('print-labels-all'),
          contentPadding: EdgeInsets.zero,
          value: all,
          title: Text(l10n.printLabelsAllShown),
          onChanged: (on) => _edit(() {
            if (on ?? false) {
              for (final f in read.facts) {
                _copies.putIfAbsent(f.itemId, () => 1);
              }
            } else {
              _copies.clear();
            }
          }),
        ),
        for (final f in read.facts) _itemRow(context, l10n, f),
        const Divider(),
        LabelFormatField(
          fieldKey: const ValueKey('print-labels-format'),
          label: l10n.printLabelsFormatOfPrint,
          value: format.id,
          formats: offered,
          allowNone: false,
          onChanged: (v) => _edit(() => _format = v),
        ),
        if (device.rollMm == null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(l10n.printLabelsNoPrinter, key: const ValueKey('print-labels-no-printer'), style: Theme.of(context).textTheme.bodySmall),
          ),
        if (others > 0)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(l10n.printLabelsOtherFormats(others), key: const ValueKey('print-labels-other-formats')),
          ),
        const SizedBox(height: AppSpacing.sm),
        if (ticked.isEmpty)
          Text(l10n.printLabelsNothing, key: const ValueKey('print-labels-nothing'))
        else ...[
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              key: const ValueKey('print-labels-preview'),
              onPressed: () => _edit(() => _preview = !_preview),
              child: Text(l10n.reportDesignerPreview),
            ),
          ),
          if (_preview) ...[const SizedBox(height: AppSpacing.sm), LabelPreview(format: format, labels: _labels(l10n, ticked, format))],
        ],
      ],
    );
  }

  Widget _itemRow(BuildContext context, AppLocalizations l10n, ItemLabelFacts f) {
    final copies = _copies[f.itemId];
    final own = labelFormatOf(f.format);
    final subtitle = own != null
        ? labelFormatName(l10n, own)
        : f.formatLost != null
        ? l10n.printLabelsChooseAgain(f.formatLost!)
        : null;
    return Column(
      key: ValueKey('print-labels-item-${f.itemId}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CheckboxListTile(
          key: ValueKey('print-labels-tick-${f.itemId}'),
          contentPadding: EdgeInsets.zero,
          value: copies != null,
          title: Text(f.name),
          subtitle: subtitle == null ? null : Text(subtitle),
          onChanged: (on) => _edit(() => (on ?? false) ? _copies[f.itemId] = 1 : _copies.remove(f.itemId)),
        ),
        if (copies != null)
          Row(
            children: [
              IconButton(
                key: ValueKey('print-labels-less-${f.itemId}'),
                tooltip: l10n.printLabelsCopyLess,
                onPressed: copies > 1 ? () => _edit(() => _copies[f.itemId] = copies - 1) : null,
                icon: const Icon(Icons.remove),
              ),
              Text(l10n.printLabelsCopies(copies), key: ValueKey('print-labels-copies-${f.itemId}')),
              IconButton(
                key: ValueKey('print-labels-more-${f.itemId}'),
                tooltip: l10n.printLabelsCopyMore,
                onPressed: copies < 99 ? () => _edit(() => _copies[f.itemId] = copies + 1) : null,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
      ],
    );
  }
}
