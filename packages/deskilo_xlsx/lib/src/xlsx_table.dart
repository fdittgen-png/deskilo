// SPDX-License-Identifier: AGPL-3.0-or-later
/// Why a workbook cannot be read.
enum XlsxReadProblem {
  /// No zip, or a zip without a workbook in it (a Word file, an OpenDocument table).
  notAWorkbook,

  /// Excel up to 2003, or a workbook behind a password: both begin with the same eight bytes.
  oldOrLocked,

  /// A workbook that breaks off, contradicts itself or does not match its own checksums.
  damaged,

  /// More than one of the [XlsxReadLimits].
  tooLarge,
}

/// The one refusal of the reader: the [problem], and a [detail] for a log, never for a person.
class XlsxReadException implements Exception {
  /// A refusal for [problem].
  const XlsxReadException(this.problem, this.detail);

  /// Which of the four it is.
  final XlsxReadProblem problem;

  /// What was found, in English and without anything the file says.
  final String detail;

  @override
  String toString() => 'XlsxReadException(${problem.name}: $detail)';
}

/// How much of a workbook the reader takes before it stops.
class XlsxReadLimits {
  /// The defaults hold ten times the lines a business brings in one file.
  const XlsxReadLimits({this.unpackedBytes = 64 * 1024 * 1024, this.rows = 100000, this.columns = 256});

  /// The bytes of all parts together, counted while they are unpacked: the sizes a file declares are not believed.
  final int unpackedBytes;

  /// The rows with content.
  final int rows;

  /// The columns, up to the last one with content.
  final int columns;
}

/// What a cell holds.
enum XlsxCellKind {
  /// A text, or true and false.
  text,

  /// A number, a date among them.
  number,

  /// A number shown as a percentage: its text ends in a percent sign.
  percent,

  /// A formula that went wrong: its text is what the person sees, #N/A.
  error,

  /// A formula whose result the file does not hold, as programs write it that never calculate. Its text is empty.
  unsolved,
}

/// One cell with content.
class XlsxCell {
  /// A cell of [kind] with its [text].
  const XlsxCell(this.text, {this.kind = XlsxCellKind.text, this.moment});

  /// The content. A number is a decimal with a point and without an exponent, rounded to the 15 digits Excel shows; with
  /// a format of zeros alone (00000, a postal code) it has the zeros the person sees. A percentage is "20%". A date
  /// stays the number it is, days since the end of 1899: no kind of file read here has a date.
  final String text;

  /// What the content is.
  final XlsxCellKind kind;

  /// The day and time a number formatted as a date shows, so that a caller can tell a "12.5" that Excel took for the
  /// 12th of May from a number. Null for everything else.
  final DateTime? moment;

  /// Whether the cell is a number, not a text that looks like one.
  bool get isNumber => kind == XlsxCellKind.number;
}

/// One row with content, under the number a person sees beside it.
class XlsxRow {
  /// Row [number] with its [cells].
  const XlsxRow(this.number, this.cells);

  /// The row number of the sheet, from 1.
  final int number;

  /// The cells with content by column, from 0 for column A, rising.
  final Map<int, XlsxCell> cells;
}

/// The first visible sheet of a workbook.
class XlsxTable {
  /// The sheet [name] with its [rows].
  const XlsxTable({required this.name, required this.rows, this.otherSheets = const []});

  /// The name on the sheet's tab.
  final String name;

  /// The rows with content, rising.
  final List<XlsxRow> rows;

  /// The other visible sheets that hold something, by name: they are not read, and a person should hear of it.
  final List<String> otherSheets;
}
