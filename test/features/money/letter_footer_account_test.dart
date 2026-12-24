// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The footer of the standard letter: an account number a person copies from
// the paper stands on one line, and no word of the footer runs into another
// column or over the margin. Measured on the PDF.
import 'dart:io';

import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/features/money/domain/report_layout/layout_render.dart';
import 'package:deskilo/features/money/presentation/report_layout_defaults.dart';
import 'package:deskilo/features/money/presentation/report_sample_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../helpers/pdf_geometry.dart';

pw.Font _ttf(String path) => pw.Font.ttf(File(path).readAsBytesSync().buffer.asByteData());

/// The words in the footer of the shipped invoice with [fields] in place of what the sample says about the seller; what
/// [fields] does not name is empty.
Future<List<InkAt>> _footer(Map<String, Object?> fields) async {
  final data = {
    ...sampleReportData(englishL10n),
    for (final key in [
      'workspace', 'workspace_address', 'seller_vat_id', 'seller_registration', 'special_mentions', 'insurance', //
      'iban', 'bic', 'invoice_reference', 'account_holder', 'number',
    ])
      key: '',
    ...fields,
  };
  final bytes = await buildLayoutPdf(
    document: renderLayoutDocument(defaultLetterLayoutXml('invoice', const LetterStrings()), data),
    data: data,
    documentTitle: 'invoice',
    pageLabel: 'Page',
    baseFont: _ttf('assets/fonts/Roboto-Regular.ttf'),
    boldFont: _ttf('assets/fonts/Roboto-Bold.ttf'),
  );
  return textPositions(bytes).where((i) => i.page == 1 && i.yMm >= 255).toList();
}

/// The lines [words] stand on, by their height on the sheet.
Set<String> _lines(Iterable<InkAt> words) => {for (final word in words) word.yMm.toStringAsFixed(1)};

/// The right margin of the sheet less the width of a group of four.
const double _lastGroupStarts = 190 - 6.5;

void main() {
  test('a French account number stands on one line', () async {
    final words = await _footer({'iban': 'FR76 3000 1007 9412 3456 7890 185'});
    expect(words, hasLength(8), reason: 'the label and seven whole groups');
    expect(_lines(words), hasLength(1), reason: '$words');
  });

  test('the longest account number keeps its groups whole and stays inside the margin', () async {
    final words = await _footer({'iban': 'XX76 8888 8888 8888 8888 8888 8888 8888 88'});
    expect(words, hasLength(10), reason: 'the label and nine whole groups');
    expect(words.map((w) => w.xMm).reduce((a, b) => a > b ? a : b), lessThan(_lastGroupStarts));
  });

  test('a long address ends before the account begins', () async {
    final account = (await _footer({'iban': 'FR76 3000 1007 9412 3456 7890 185'})).map((w) => w.xMm).reduce((a, b) => a < b ? a : b);
    final address = await _footer({
      'workspace': 'Kontor am Alten Hafen',
      'workspace_address': [for (var i = 0; i < 30; i++) 'Str'].join(' '),
    });
    expect(_lines(address).length, greaterThan(2), reason: 'the address takes more than one line');
    expect(address.map((w) => w.xMm).reduce((a, b) => a > b ? a : b), lessThan(account - 4));
  });

  test('the number of the document is still in the footer, beside the name', () async {
    final without = await _footer({'workspace': 'Kontor'});
    final named = await _footer({'workspace': 'Kontor', 'number': '2026-0042'});
    expect(named.length, greaterThan(without.length));
    expect(_lines(named), hasLength(1));
  });
}
