// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Values inside band markup.
//
// The grammar of a band (report_blocks.dart) reads a finished text line by line, and at that point nobody can tell what
// the designer typed from what a value brought along: a customer named "A | B" would become a table row, "# 5" a title.
// So whoever fills a template guards the values first. The signs that mean something to the grammar are carried as
// private characters no font and no keyboard has, and the grammar opens them again when it stores a text.

/// Stands for a bar, which would divide a row into cells.
const _bar = '\u{E000}';

/// Stands for two stars, which would be read as bold.
const _stars = '\u{E001}';

/// Stands in front of a line that would begin like a heading, a divider, a picture or a column fence.
const _plainLine = '\u{E002}';

/// Stands for the line break of a value: inside a row it stays in its cell, elsewhere it divides the lines.
const guardedLineBreak = '\u{E003}';

final _signs = RegExp('[$_bar$_stars$_plainLine$guardedLineBreak]');
final _lineBreaks = RegExp(r'\r\n?|\n');

/// A marker at the start of a line, behind any blank the grammar trims; U+0085 is one of them and no \s of an expression.
final _markerAtLineStart = RegExp(r'^(?=(?:[^\S\n]|\x85)*(?:#|>|=|---|!\[|:::))', multiLine: true);

/// [value] so that the band grammar reads it as plain text.
///
/// A private character the value itself holds is dropped: no font draws it, and it would be read as a sign.
String guardMarkup(String value) => value
    .replaceAll(_signs, '')
    .replaceAll(_lineBreaks, '\n')
    .replaceAll(_markerAtLineStart, _plainLine)
    .replaceAll('|', _bar)
    .replaceAll('**', _stars)
    .replaceAll('\n', guardedLineBreak);

/// The text a guarded value stands for; called when a block is made.
String openMarkup(String text) => text.contains(_signs)
    ? text
        .replaceAll(_plainLine, '')
        .replaceAll(_bar, '|')
        .replaceAll(_stars, '**')
        .replaceAll(guardedLineBreak, '\n')
    : text;
