// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The payment code as an invoice or a reminder prints it: the square of 30 mm,
// the words that say what it is for and the amount, beside the payment terms.
import 'dart:convert' show latin1;
import 'dart:typed_data';

import 'package:deskilo_document_model/report_blocks.dart';
import 'package:deskilo_document_pdf/page_flow.dart';
import 'package:deskilo_document_pdf/pdf_text.dart';
import 'package:deskilo_document_pdf/report_block_widgets.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'credit_transfer_code.dart';
import 'invoice_pdf_style.dart';

/// The name a report design places the payment code by, as it places a picture.
const paymentCodeName = 'payment_code';

const _side = 30 * PdfPageFormat.mm;

/// The printed code: the square, under it [caption] and [amount] in digits.
pw.Widget creditTransferCodeBlock(
  CreditTransferCode code, {
  required String caption,
  required String amount,
}) => pw.Row(
  mainAxisAlignment: pw.MainAxisAlignment.end,
  children: [
    // bounded, so that a caption wider than its place breaks instead of running over the margin
    pw.Flexible(child: pw.Column(
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        pw.BarcodeWidget(
          barcode: pw.Barcode.qrCode(errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium),
          data: code.text,
          width: _side,
          height: _side,
          drawText: false,
        ),
        pw.SizedBox(height: 3),
        PdfText(caption, textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 8, color: pdfInk)),
        PdfText(amount, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: pdfInk)),
      ],
    )),
  ],
);

/// The blocks of a letter's [body] with [code] beside its last lines in small print, where the payment terms stand;
/// a body without any carries the code under it.
List<pw.Widget> bodyWithPaymentCode(
  List<ReportBlock> body,
  pw.Widget? code, {
  Map<String, Uint8List> images = const {},
}) {
  List<pw.Widget> drawn(Iterable<ReportBlock> blocks) => reportBlockWidgets([...blocks], images: images);
  if (code == null) return drawn(body);
  final end = body.lastIndexWhere((b) => b is ReportMuted) + 1;
  if (end == 0) return [...drawn(body), pw.SizedBox(height: 8), code];
  var start = end;
  while (start > 0 && body[start - 1] is ReportMuted) {
    start--;
  }
  return [
    ...drawn(body.take(start)),
    besidePaymentCode(drawn(body.sublist(start, end)), code),
    ...drawn(body.skip(end)),
  ];
}

/// [content] with [code] at its right; under it where no page holds the two, as below the terms of sale of a page or more.
pw.Widget besidePaymentCode(List<pw.Widget> content, pw.Widget code) => WholeOrParts(
  parts: [...content, pw.SizedBox(height: 8), code],
  whole: _beside(content, code),
);

/// [content] and [code] side by side.
pw.Widget _beside(List<pw.Widget> content, pw.Widget code) => pw.Row(
  crossAxisAlignment: pw.CrossAxisAlignment.start,
  children: [
    pw.Expanded(
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: content),
    ),
    pw.SizedBox(width: 16),
    // the caption may be wider than the square
    pw.SizedBox(width: _side + 30, child: code),
  ],
);

/// How many pages [pdf] has, read from its page objects.
int pdfPageCount(List<int> pdf) => RegExp(r'/Type\s*/Page(?![a-zA-Z])').allMatches(latin1.decode(pdf)).length;
