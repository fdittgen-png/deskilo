// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The letterhead over an envelope window: 25 mm that nothing of the sender may leave. A taller one is scaled down as a
// whole, so no part of it is lost and none of it reaches the window.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/features/money/domain/report_layout/layout_render.dart';
import 'package:deskilo/features/money/domain/report_layout/pdf_geometry.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../helpers/pdf_text.dart';

const _pixel = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late pw.Font font;
  setUpAll(() async => font = pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf')));

  /// A letter with [head] as its letterhead of 25 mm and the window at the right.
  Future<Uint8List> letter(String head) => buildLayoutPdf(
        document: renderLayoutDocument('<report-layout margin="20mm"><header height="25mm">$head</header>'
            '<recipient window="fr"/><body y="90mm"><text>content</text></body></report-layout>', const {}),
        data: const {}, documentTitle: 't', pageLabel: 'Page', baseFont: font, boldFont: font,
        images: {'logo': base64Decode(_pixel)});

  /// The lines of the letterhead, each with its height on the page, asserted to stand above the window.
  Future<List<double>> heights(String head, List<String> words) async {
    final pdf = await letter(head);
    for (final word in [...words, 'content']) {
      expect(pdfPageLines(pdf).single, contains(word));
    }
    final ink = [for (final at in textPositions(pdf)) at.yMm]..sort();
    expect(ink.last, greaterThan(90));
    for (final y in ink.take(ink.length - 1)) {
      expect(y, inInclusiveRange(20, 45));
    }
    return ink;
  }

  test('a picture taller than the letterhead takes nothing away', () async {
    await heights('<image name="logo" h="26mm"/><text style="heading">Business</text><text>Street</text>', ['Business', 'Street']);
  });

  test('more lines than fit are all there, smaller', () async {
    final names = [for (var i = 0; i < 12; i++) 'sender$i'];
    await heights(names.map((n) => '<text>$n</text>').join(), names);
  });

  test('a placed element below the letterhead is scaled in with the rest', () async {
    await heights('<text>Business</text><text x="0" y="40mm">low</text>', ['Business', 'low']);
    await heights('<text>Business</text><text x="0" y="22mm">one\ntwo\nthree</text>', ['Business', 'three']);
  });

  test('a margin down to the window leaves the letter readable, without a letterhead', () async {
    final pdf = await buildLayoutPdf(
      document: renderLayoutDocument('<report-layout margin="20mm" margin-top="45mm"><header><text>Business</text></header>'
          '<recipient window="fr"/><body y="90mm"><text>content</text></body></report-layout>', const {}),
      data: const {}, documentTitle: 't', pageLabel: 'Page', baseFont: font, boldFont: font);
    expect(String.fromCharCodes(pdf), isNot(contains('NaN')));
    expect(textPositions(pdf).single.yMm, inInclusiveRange(90, 100));
  });

  test('a letterhead that fits stands where it stood', () async {
    final ink = await heights('<image name="logo" h="12mm"/><text style="heading">Business</text>', ['Business']);
    expect(ink.first, closeTo(38.55, 0.05));
  });
}
