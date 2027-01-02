// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person can read of the texts on a page: the words that are broken over two lines, and the texts that end
// before their last word.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// The paragraphs under [within].
Iterable<RenderParagraph> _paragraphs(WidgetTester tester, Finder within) => tester
    .renderObjectList<RenderParagraph>(find.descendant(of: within, matching: find.byType(RichText), matchRoot: true))
    .where((paragraph) => paragraph.hasSize && !paragraph.size.isEmpty);

/// The words under [within] whose letters stand on more than one line. A hyphen and a slash may end a line.
List<String> brokenWords(WidgetTester tester, Finder within) => [
  for (final paragraph in _paragraphs(tester, within))
    for (final word in RegExp(r'[^\s/-]+').allMatches(paragraph.text.toPlainText()))
      if (paragraph
              .getBoxesForSelection(TextSelection(baseOffset: word.start, extentOffset: word.end))
              .map((box) => box.top.round())
              .toSet()
              .length >
          1)
        word.group(0)!,
];

/// The texts under [within] that end with "…" or are cut at their last line.
List<String> cutTexts(WidgetTester tester, Finder within) => [
  for (final paragraph in _paragraphs(tester, within))
    if (paragraph.didExceedMaxLines) paragraph.text.toPlainText(),
];
