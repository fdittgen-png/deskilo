// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4481 -- an app has no browser print dialog: it prints on its own printers, so nothing here is offered.
import 'dart:typed_data';

const pdfPrintAvailable = false;

Future<void> printPdf(Uint8List bytes, {required String name}) async =>
    throw UnsupportedError(
      'a PDF is printed through the print dialog on the web only',
    );
