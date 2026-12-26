// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one way labels leave this device, whatever they are for: an A4 sheet as a PDF through the system print or share, a tag
// through the till printer.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/files/file_delivery.dart';
import '../../../core/files/file_delivery_notice.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../money/domain/escpos_receipt.dart';
import '../../money/domain/till_printer_settings.dart';
import '../../money/providers/till_printer_providers.dart';
import '../domain/item_labels.dart';
import '../domain/label_formats.dart';

/// What differs from print to print: the name of the PDF, what is said when [sent] labels went to the printer, and how the
/// print is tried [again].
typedef LabelPrintWords = ({String fileName, String Function(int count) sent, VoidCallback again});

/// The till printer of this device; one that cannot be read is none, and the sheets are still offered.
Future<TillPrinterSettings> readLabelPrinter(WidgetRef ref) => guardRead(
  domain: 'stock',
  message: 'the till printer of this device could not be read for labels',
  read: () => ref.read(tillPrinterSettingsProvider.future),
  fallback: (_) => const TillPrinterSettings(),
);

/// What a device with [printer] prints labels on.
LabelDevice labelDeviceOf(TillPrinterSettings printer) => LabelDevice(rollMm: printer.configured ? printer.paperMm : null);

/// The labels on their way out of the window that shows them.
class LabelPrint {
  const LabelPrint(this._context, this._ref);

  final BuildContext _context;
  final WidgetRef _ref;

  /// Prints [labels] in [format]; what goes wrong is said and traced here.
  Future<void> send(
    List<PrintedLabel> labels,
    LabelFormat format,
    TillPrinterSettings printer,
    LabelPrintWords words,
  ) async {
    final failed = _context.l10n.printLabelsFailed;
    if (format.medium == LabelMedium.a4Sheet) {
      await runGuarded(
        _context,
        domain: 'stock',
        message: 'the shelf labels were not made',
        errorText: failed,
        action: () async {
          final regular = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
          final bold = await rootBundle.load('assets/fonts/Roboto-Bold.ttf');
          final bytes = await buildShelfLabelsPdf(format: format, labels: labels, baseFont: pw.Font.ttf(regular), boldFont: pw.Font.ttf(bold));
          if (!_context.mounted) return;
          final delivery = await deliverFile(_context, _ref, bytes: bytes, fileName: words.fileName);
          if (!_context.mounted) return;
          announceFileDelivery(_context, delivery, retry: words.again);
        },
      );
      return;
    }
    final tags = [
      for (final l in labels)
        TagPrint(
          name: l.name,
          price: l.price,
          unitPrice: l.unitPrice,
          text: l.text,
          barcode: l.barcode?.data ?? '',
          ean13: l.barcode?.symbology == LabelSymbology.ean13,
        ),
    ];
    await runGuarded(
      _context,
      domain: 'stock',
      message: 'the price tags were not printed',
      errorText: failed,
      action: () async {
        await _ref.read(receiptSenderProvider(printer)).send(encodeTags(tags, printer.profile));
        if (_context.mounted) AppSnack.success(_context, words.sent(tags.length));
      },
    );
  }
}
