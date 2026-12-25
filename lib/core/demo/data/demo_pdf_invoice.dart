// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoice inside a PDF somebody uploads in the Demo, where no server reads it: a small reading of the files a PDF
// carries, enough for a Factur-X or ZUGFeRD invoice as it is usually written.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart' show ZLibDecoder;

import '../../trace/trace_logger.dart';

/// What the description of a file inside a PDF says of itself.
final _attached = RegExp(r'/Type\s*/EmbeddedFile\b');

/// The line before the bytes of an object.
final _content = RegExp(r'\bstream\r?\n');

/// The first element of an invoice, after the lines an XML may begin with.
final _invoice = RegExp(
  r'^\s*(?:<\?.*?\?>\s*|<!--.*?-->\s*)*<(?:[\w.-]+:)?(?:CrossIndustryInvoice|Invoice|CreditNote)[\s/>]',
  dotAll: true,
);

/// The XML of the invoice the PDF [bytes] carry, or null when none is found: the PDF then has no invoice data for the Demo.
String? demoInvoiceInPdf(Uint8List bytes) {
  // one character for each byte, so that a place in the text is a place in the file
  final text = latin1.decode(bytes);
  for (final said in _attached.allMatches(text)) {
    final content = _content.allMatches(text, said.end).firstOrNull;
    if (content == null) break;
    final end = text.indexOf('endstream', content.end);
    if (end < 0) break;
    // the filter may be named before the type as well as after it
    final description = text.substring(text.lastIndexOf('obj', said.start) + 1, content.start);
    final xml = _textOf(bytes.sublist(content.end, end), packed: description.contains('/FlateDecode'));
    if (xml != null && _invoice.hasMatch(xml)) return xml;
  }
  return null;
}

/// The text of an attached file, unpacked when it is [packed]; null when it cannot be read.
String? _textOf(Uint8List content, {required bool packed}) {
  try {
    return utf8.decode(packed ? const ZLibDecoder().decodeBytes(content) : content).trimRight();
  } on Object catch (e, st) {
    // an attachment of another kind is not the invoice; the next one is looked at
    TraceLogger.instance.log(TraceLevel.debug, 'demo', 'a file in a PDF is no text', error: e, stackTrace: st);
    return null;
  }
}
