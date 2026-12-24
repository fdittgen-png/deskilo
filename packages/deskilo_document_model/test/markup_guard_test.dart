// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A value stays what it is, whatever the band grammar would make of it.
import 'package:deskilo_document_model/markup_guard.dart';
import 'package:deskilo_document_model/report_blocks.dart';
import 'package:test/test.dart';

/// What a block says, in a form a failing test shows in full.
String _said(ReportBlock block) => switch (block) {
      ReportHeading(:final text) => 'heading($text)',
      ReportSubheading(:final text) => 'subheading($text)',
      ReportText(:final text) => 'text($text)',
      ReportMuted(:final text) => 'muted($text)',
      ReportTableRow(:final cells, :final bold) => '${bold ? 'bold ' : ''}row(${cells.join('/')})',
      ReportImage(:final name) => 'image($name)',
      ReportColumns(:final columns) => 'columns(${[for (final c in columns) c.map(_said).join(',')].join(' ; ')})',
      ReportDivider() => 'divider',
      ReportSpacer() => 'spacer',
    };

/// The blocks of [template] with [value] filled in for '@', as the callers fill it: guarded.
List<String> _filled(String template, String value) =>
    parseReportMarkup(template.replaceAll('@', guardMarkup(value))).map(_said).toList();

void main() {
  /// Values that look like markup, each the text of a line on its own.
  const values = [
    'A | B', '# 12 rue X', '## 3', '> 5', '= 4 | 5', '---', '--- a', '![logo]', ':::', '|||', '2 ** 3', '**x**', '#', '>', '=', //
  ];

  test('a guarded value is opened to what it was', () {
    for (final value in [...values, 'plain', '', 'one\ntwo', 'one\n# two\n\n| three']) {
      expect(openMarkup(guardMarkup(value)), value);
    }
  });

  test('a plain value is not touched', () {
    const plain = 'Alex Sample, 12 rue X - 3 * 4 = 12: yes!';
    expect(guardMarkup(plain), plain);
  });

  test('a value alone on its line prints as it is', () {
    for (final value in values) {
      expect(_filled('@', value), ['text($value)'], reason: value);
    }
  });

  test('a blank in front of a marker does not hide it from the guard', () {
    // the blanks the grammar trims: next line, the space that does not break, the byte order mark
    for (final blank in ['\u{85}', '\u{A0}', '\u{FEFF}']) {
      for (final marker in ['# 5', '## 5', '> 5', '= 4', '---', '![logo]', ':::']) {
        expect(_filled('@', '$blank$marker'), ['text($blank$marker)'],
            reason: 'U+${blank.codeUnitAt(0).toRadixString(16)} before $marker');
      }
    }
  });

  test('a value keeps to the heading, the small print and the cell it stands in', () {
    for (final value in values) {
      expect(_filled('# @', value), ['heading($value)'], reason: value);
      expect(_filled('> @', value), ['muted($value)'], reason: value);
      expect(_filled('@ | 10', value), ['row($value/10)'], reason: value);
      expect(_filled('= @ | 10', value), ['bold row($value/10)'], reason: value);
      expect(_filled('**@** | **10**', value), ['bold row($value/10)'], reason: value);
      expect(_filled(':::\n@\n|||\nright\n:::', value), ['columns(text($value) ; text(right))'], reason: value);
    }
  });

  test('the lines of a value stay in the cell of a row, and divide the lines elsewhere', () {
    expect(_filled('@ | 10', 'Room\nTuesday'), ['row(Room\nTuesday/10)']);
    expect(_filled('@ | 10', 'Room\r\nTuesday'), ['row(Room\nTuesday/10)']);
    expect(_filled('@', 'Street 1\n# Town'), ['text(Street 1)', 'text(# Town)']);
    expect(_filled('> @', 'Street 1\nTown'), ['muted(Street 1)', 'text(Town)']);
    expect(_filled(':::\n@\n|||\nright\n:::', 'Street 1\nTown'), ['columns(text(Street 1),text(Town) ; text(right))']);
  });

  test('a value cannot smuggle in the signs of the guard', () {
    expect(_filled('@', 'a\u{E003}:::\u{E003}b\u{E000}c\u{E001}'), ['text(a:::bc)']);
  });

  test('the name of a picture is opened too', () {
    expect(_filled('![@|xl|center]', 'plan | two'), ['image(plan | two)']);
  });

  test('a line that is only a marker prints nothing', () {
    for (final template in ['# @', '## @', '> @', '= @', '**@**']) {
      expect(_filled('before\n$template\nafter', ''), ['text(before)', 'text(after)'], reason: template);
    }
  });

  test('what the designer typed is markup as before', () {
    expect(parseReportMarkup('# A\n## B\n> C\n---\nx | y\n= x | y\n**z**').map(_said),
        ['heading(A)', 'subheading(B)', 'muted(C)', 'divider', 'row(x/y)', 'bold row(x/y)', 'text(z)']);
  });
}
