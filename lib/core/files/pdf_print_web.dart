// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4481 -- the browser prints a PDF the way a page asks it to: the bytes as a blob in a hidden frame, whose window
// opens the print dialog once the document is loaded. The frame and the blob stay a minute, since removing them at
// once would close the dialog in some browsers.
import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'pdf_print_constants.dart';

const pdfPrintAvailable = true;

Future<void> printPdf(Uint8List bytes, {required String name}) async {
  final blob = web.Blob(
    [bytes.toJS].toJS,
    web.BlobPropertyBag(type: 'application/pdf'),
  );
  final url = web.URL.createObjectURL(blob);
  final frame = web.document.createElement('iframe') as web.HTMLIFrameElement
    ..title = name
    ..src = url;
  // off-screen, not display:none: a frame that is not laid out prints nothing in some browsers
  frame.style
    ..position = 'fixed'
    ..right = '0'
    ..bottom = '0'
    ..width = '0'
    ..height = '0'
    ..border = '0';
  final loaded = Completer<void>();
  frame.onload = ((web.Event _) {
    if (!loaded.isCompleted) loaded.complete();
  }).toJS;
  web.document.body!.appendChild(frame);
  await loaded.future;
  frame.contentWindow!.print();
  Timer(pdfPrintFrameKept, () {
    frame.remove();
    web.URL.revokeObjectURL(url);
  });
}
