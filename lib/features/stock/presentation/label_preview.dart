// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Labels on the screen as they will print, whatever they are for: the items of the shop or the units of a delivery.
import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pw show Barcode, BarcodeBar;

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../domain/item_labels.dart';
import '../domain/label_formats.dart';

/// The labels as they will print: the A4 pages in the format's grid, or the tags at the roll's width.
class LabelPreview extends StatelessWidget {
  const LabelPreview({required this.format, required this.labels, super.key});

  final LabelFormat format;
  final List<PrintedLabel> labels;

  /// The words on the label are black on its white paper in every theme.
  static TextStyle? _ink(TextStyle? style) => style?.copyWith(color: Colors.black);

  @override
  Widget build(BuildContext context) => format.medium == LabelMedium.thermalRoll ? _tags(context) : _pages(context);

  /// The tags one below the other, as wide as their roll.
  Widget _tags(BuildContext context) {
    final text = Theme.of(context).textTheme;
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
              style: _ink(text.bodyMedium)!.copyWith(fontFamily: 'monospace'),
              textAlign: TextAlign.center,
              child: Column(
                children: [
                  Text(l.name, style: _ink(text.titleSmall)),
                  if (l.price.isNotEmpty) Text(l.price, style: _ink(text.headlineSmall)),
                  if (l.unitPrice.isNotEmpty) Text(l.unitPrice),
                  if (l.text.isNotEmpty) Text(l.text),
                  if (l.barcode case final barcode?) ...[_Bars(barcode), Text(barcode.data, style: _ink(text.labelSmall))],
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// The A4 pages with the labels in their grid.
  Widget _pages(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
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
                            padding: AppSpacing.xsAll,
                            decoration: BoxDecoration(border: Border.all(color: Colors.black26, width: 0.5)),
                            child: FittedBox(
                              alignment: Alignment.topLeft,
                              fit: BoxFit.scaleDown,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(l.name, style: _ink(text.titleSmall)),
                                  if (l.price.isNotEmpty) Text(l.price, style: _ink(text.titleLarge)),
                                  if (l.unitPrice.isNotEmpty) Text(l.unitPrice, style: _ink(text.labelSmall)),
                                  if (l.text.isNotEmpty) Text(l.text, style: _ink(text.bodySmall)),
                                  if (l.barcode case final barcode?) ...[_Bars(barcode), Text(barcode.data, style: _ink(text.labelSmall))],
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

/// The bars of a barcode, drawn from the same code that draws them on the printed sheet.
class _Bars extends StatelessWidget {
  const _Bars(this.barcode);

  final LabelBarcode barcode;

  @override
  Widget build(BuildContext context) => CustomPaint(
    key: ValueKey('label-bars-${barcode.data}'),
    size: const Size(140, 28),
    painter: _BarsPainter(barcode),
  );
}

/// Paints the bars of [barcode] over the whole width.
class _BarsPainter extends CustomPainter {
  const _BarsPainter(this.barcode);

  final LabelBarcode barcode;

  @override
  void paint(Canvas canvas, Size size) {
    final code = barcode.symbology == LabelSymbology.ean13 ? pw.Barcode.ean13() : pw.Barcode.code128();
    // an item's own code is free text: what the symbology refuses leaves the place blank, its text stands below
    if (!code.isValid(barcode.data)) return;
    final ink = Paint()..color = Colors.black;
    for (final bar in code.make(barcode.data, width: size.width, height: size.height)) {
      if (bar is pw.BarcodeBar && bar.black) canvas.drawRect(Rect.fromLTWH(bar.left, bar.top, bar.width, bar.height), ink);
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.barcode.data != barcode.data;
}
