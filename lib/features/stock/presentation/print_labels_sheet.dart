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
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/files/file_delivery.dart';
import '../../../core/files/file_delivery_notice.dart';
import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/money_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/loading_view.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/escpos_receipt.dart';
import '../../money/domain/till_printer_settings.dart';
import '../../money/presentation/standalone/line_unit_text.dart';
import '../../money/providers/till_printer_providers.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/item_labels.dart';
import '../domain/label_formats.dart';
import '../providers/stock_providers.dart';
import 'label_format_field.dart';

/// Opens Print labels for [items] (the items the list shows, by id and name), [selected] ticked to begin with.
Future<void> showPrintLabels(
  BuildContext context, {
  required String workspaceId,
  required List<({String id, String name})> items,
  Set<String> selected = const {},
}) => showDialog<void>(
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

  late final Future<_Read> _read = _load();

  Future<_Read> _load() async {
    final ids = [for (final i in widget.items.take(_maxItems)) i.id];
    final facts = await ref.read(stockLabelsProvider).items(widget.workspaceId, ids);
    final printer = await guardRead(
      domain: 'stock',
      message: 'the till printer of this device could not be read for labels',
      read: () => ref.read(tillPrinterSettingsProvider.future),
      fallback: (_) => const TillPrinterSettings(),
    );
    return (facts: facts, printer: printer);
  }

  /// The most the server reads in one go.
  static const _maxItems = 500;

  LabelDevice _device(TillPrinterSettings printer) => LabelDevice(rollMm: printer.configured ? printer.paperMm : null);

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
    final l10n = context.l10n;
    setState(() => _printing = true);
    try {
      if (format.medium == LabelMedium.a4Sheet) {
        await runGuarded(
          context,
          domain: 'stock',
          message: 'the shelf labels were not made',
          errorText: l10n.printLabelsFailed,
          action: () async {
            final regular = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
            final bold = await rootBundle.load('assets/fonts/Roboto-Bold.ttf');
            final bytes = await buildShelfLabelsPdf(format: format, labels: labels, baseFont: pw.Font.ttf(regular), boldFont: pw.Font.ttf(bold));
            if (!mounted) return;
            final delivery = await deliverFile(context, ref, bytes: bytes, fileName: 'deskilo-shelf-labels.pdf');
            if (!mounted) return;
            announceFileDelivery(context, delivery, retry: () => unawaited(_print(labels, format, printer)));
          },
        );
        return;
      }
      final tags = [
        for (final l in labels)
          TagPrint(name: l.name, price: l.price, unitPrice: l.unitPrice, barcode: l.barcode?.data ?? '', ean13: l.barcode?.symbology == LabelSymbology.ean13),
      ];
      try {
        await ref.read(receiptSenderProvider(printer)).send(encodeTags(tags, printer.profile));
        if (mounted) AppSnack.success(context, l10n.printLabelsTagsSent(tags.length));
      } on Object catch (e, st) {
        // the printer is out of reach or refused the job: nothing is lost, the tags can be printed again
        TraceLogger.instance.warn('stock', 'the price tags were not printed', error: e, stackTrace: st);
        if (mounted) AppSnack.error(context, l10n.printLabelsFailed);
      }
    } finally {
      if (mounted) setState(() => _printing = false);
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
          HelpDot(l10n.printLabelsAction, anchor: HelpAnchor.moneyStockLabels),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: FutureBuilder<_Read>(
          future: _read,
          builder: (context, snapshot) {
            if (snapshot.hasError) return Text(l10n.printLabelsReadFailed, key: const ValueKey('print-labels-read-failed'));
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
            final offered = read == null ? const <LabelFormat>[] : labelFormatsFor(_device(read.printer));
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
    final device = _device(read.printer);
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
          onChanged: (on) => setState(() {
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
          onChanged: (v) => setState(() => _format = v),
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
              onPressed: () => setState(() => _preview = !_preview),
              child: Text(l10n.printLabelsPreview),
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
          onChanged: (on) => setState(() => (on ?? false) ? _copies[f.itemId] = 1 : _copies.remove(f.itemId)),
        ),
        if (copies != null)
          Row(
            children: [
              IconButton(
                key: ValueKey('print-labels-less-${f.itemId}'),
                tooltip: l10n.printLabelsCopyLess,
                onPressed: copies > 1 ? () => setState(() => _copies[f.itemId] = copies - 1) : null,
                icon: const Icon(Icons.remove),
              ),
              Text(l10n.printLabelsCopies(copies), key: ValueKey('print-labels-copies-${f.itemId}')),
              IconButton(
                key: ValueKey('print-labels-more-${f.itemId}'),
                tooltip: l10n.printLabelsCopyMore,
                onPressed: copies < 99 ? () => setState(() => _copies[f.itemId] = copies + 1) : null,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
      ],
    );
  }
}

/// The labels as they will print: the A4 pages in the format's grid, or the tags at the roll's width.
class LabelPreview extends StatelessWidget {
  const LabelPreview({super.key, required this.format, required this.labels});

  final LabelFormat format;
  final List<PrintedLabel> labels;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (format.medium == LabelMedium.thermalRoll) {
      // a roll of 58 mm shown 58 * 3 logical pixels wide, and so on
      return Column(
        key: const ValueKey('label-preview-roll'),
        children: [
          for (final (i, l) in labels.indexed)
            Container(
              key: ValueKey('label-preview-tag-$i'),
              width: format.widthMm * 3,
              margin: const EdgeInsets.only(bottom: AppSpacing.xs),
              padding: const EdgeInsets.all(AppSpacing.xs),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: Colors.black26),
              ),
              child: DefaultTextStyle(
                style: const TextStyle(color: Colors.black, fontFamily: 'monospace'),
                textAlign: TextAlign.center,
                child: Column(
                  children: [
                    Text(l.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                    if (l.price.isNotEmpty) Text(l.price, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 22)),
                    if (l.unitPrice.isNotEmpty) Text(l.unitPrice),
                    if (l.barcode != null) Text(l.barcode!.data, style: const TextStyle(fontSize: 11)),
                  ],
                ),
              ),
            ),
        ],
      );
    }
    final pages = shelfPagesOf(format, labels.length);
    return Column(
      key: const ValueKey('label-preview-sheet'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.printLabelsPages(pages), key: const ValueKey('label-preview-pages')),
        for (var p = 0; p < pages; p++)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: AspectRatio(
              key: ValueKey('label-preview-page-$p'),
              aspectRatio: 210 / 297,
              child: LayoutBuilder(
                builder: (context, box) {
                  final mm = box.maxWidth / 210;
                  final chunk = labels.skip(p * format.perPage).take(format.perPage).toList();
                  return Container(
                    color: Colors.white,
                    alignment: Alignment.center,
                    child: Wrap(
                      children: [
                        for (final l in chunk)
                          Container(
                            width: format.widthMm * mm,
                            height: format.heightMm * mm,
                            padding: EdgeInsets.all(mm * 2),
                            decoration: BoxDecoration(border: Border.all(color: Colors.black26, width: 0.5)),
                            child: FittedBox(
                              alignment: Alignment.topLeft,
                              fit: BoxFit.scaleDown,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l.name,
                                    style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
                                  ),
                                  if (l.price.isNotEmpty)
                                    Text(
                                      l.price,
                                      style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 18),
                                    ),
                                  if (l.unitPrice.isNotEmpty) Text(l.unitPrice, style: const TextStyle(color: Colors.black, fontSize: 10)),
                                  if (l.barcode != null) Text(l.barcode!.data, style: const TextStyle(color: Colors.black, fontSize: 9)),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}
