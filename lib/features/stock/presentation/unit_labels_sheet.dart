// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Print labels for the units of a delivery: one for each of the customer's codes, on the sizes the shop's labels have. It
// reads nothing of the stock, so whoever may deliver may print them. The size printed last is kept on this device.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/storage/prefs_stores.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/loading_view.dart';
import '../../../core/ui/open_modal.dart';
import '../../money/domain/till_printer_settings.dart';
import '../../money/providers/goods_delivery_providers.dart' show unitLabelPrinterProvider;
import '../domain/item_labels.dart';
import '../domain/label_formats.dart';
import 'label_format_field.dart';
import 'label_preview.dart';
import 'label_printing.dart';

/// Puts the shop's labels behind the deliveries, which know nothing of the stock.
final unitLabelsFromStock = unitLabelPrinterProvider.overrideWithValue(
  (context, units) => showAppDialog<void>(context: context, builder: (_) => UnitLabelsDialog(units: units)),
);

/// The size of the labels of a delivery's units printed last on this device.
const _lastFormat = PrefsStringStore('unit_labels_format');

/// The labels of [units], a name and a code each. Opened through the seam; public for a test alone.
@visibleForTesting
class UnitLabelsDialog extends ConsumerStatefulWidget {
  const UnitLabelsDialog({required this.units, super.key});

  final List<({String name, String code})> units;

  @override
  ConsumerState<UnitLabelsDialog> createState() => _UnitLabelsState();
}

class _UnitLabelsState extends ConsumerState<UnitLabelsDialog> {
  TillPrinterSettings? _printer;
  String? _format;
  bool _preview = false;
  bool _printing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  /// Reads this device's printer and the size it printed last.
  Future<void> _load() async {
    final printer = await readLabelPrinter(ref);
    final last = await guardRead<String?>(
      domain: 'stock',
      message: 'the last size of unit labels was not read',
      read: _lastFormat.read,
      fallback: (_) => null,
    );
    if (!mounted) return;
    _edit(() {
      _printer = printer;
      _format = last;
    });
  }

  /// Every change of the dialog goes through here: one rebuild.
  void _edit(VoidCallback change) => setState(change);

  /// A label for each unit in [format].
  List<PrintedLabel> _labels(LabelFormat format) => [
    for (final unit in widget.units) PrintedLabel.ofUnit(format, name: unit.name, code: unit.code),
  ];

  /// Prints the labels and keeps their size for the next time.
  Future<void> _print(LabelFormat format, TillPrinterSettings printer) async {
    final sent = context.l10n.unitLabelsSent;
    _edit(() => _printing = true);
    try {
      await guardRead<void>(
        domain: 'stock',
        message: 'the size of unit labels was not kept',
        read: () => _lastFormat.write(format.id),
        fallback: (_) {},
      );
      if (!mounted) return;
      await LabelPrint(context, ref).send(_labels(format), format, printer, (
        fileName: 'deskilo-unit-labels.pdf',
        sent: sent,
        again: () => unawaited(_print(format, printer)),
      ));
    } finally {
      if (mounted) _edit(() => _printing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final printer = _printer;
    final offered = printer == null ? const <LabelFormat>[] : labelFormatsFor(labelDeviceOf(printer));
    final format = offered.where((f) => f.id == _format).firstOrNull ?? offered.firstOrNull;
    return AlertDialog(
      key: const ValueKey('unit-labels'),
      title: Text(l10n.printLabelsAction),
      content: SizedBox(
        width: 520,
        child: format == null ? const LoadingView() : SingleChildScrollView(child: _body(context, format, offered)),
      ),
      actions: [
        TextButton(
          key: const ValueKey('unit-labels-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('unit-labels-print'),
          onPressed: printer == null || format == null || _printing ? null : () => unawaited(_print(format, printer)),
          child: Text(l10n.printLabelsPrint),
        ),
      ],
    );
  }

  /// The size, what prints as text on it, and the preview.
  Widget _body(BuildContext context, LabelFormat format, List<LabelFormat> offered) {
    final l10n = context.l10n;
    final labels = _labels(format);
    final asText = [for (final l in labels) if (l.text.isNotEmpty) l.text];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LabelFormatField(
          fieldKey: const ValueKey('unit-labels-format'),
          label: l10n.printLabelsFormatOfPrint,
          value: format.id,
          formats: offered,
          allowNone: false,
          onChanged: (id) => _edit(() => _format = id),
        ),
        if (asText.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(l10n.unitLabelsAsText(asText.length, asText.join(', ')), key: const ValueKey('unit-labels-as-text')),
        ],
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton(
          key: const ValueKey('unit-labels-preview'),
          onPressed: () => _edit(() => _preview = !_preview),
          child: Text(l10n.reportDesignerPreview),
        ),
        if (_preview) ...[const SizedBox(height: AppSpacing.sm), LabelPreview(format: format, labels: labels)],
      ],
    );
  }
}
