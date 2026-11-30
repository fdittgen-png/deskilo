// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4481 -- printing a PDF through the browser's own print dialog. On the web a document is handed to a hidden frame
// whose window prints it; an app keeps its own printers (the till's ESC/POS one) and has no such dialog here. Tests
// override both providers to capture the bytes.
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'pdf_print_io.dart'
    if (dart.library.js_interop) 'pdf_print_web.dart'
    as impl;

/// Opens the print dialog on the PDF [bytes], titled [name].
typedef PdfPrinter = Future<void> Function(
  Uint8List bytes, {
  required String name,
});

/// Whether this build prints a PDF through a print dialog: on the web.
final pdfPrintAvailableProvider = Provider<bool>(
  (ref) => impl.pdfPrintAvailable,
);

/// The print dialog for a PDF; refused where [pdfPrintAvailableProvider] is false.
final pdfPrinterProvider = Provider<PdfPrinter>((ref) => impl.printPdf);
