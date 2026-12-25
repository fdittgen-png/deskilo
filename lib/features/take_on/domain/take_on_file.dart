// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/failure/app_failure.dart' show TypedRefusal;
import 'take_on_kind.dart';

/// One line of a file, under the row number the person sees in their own table.
class TakeOnLine {
  /// The line in [row] with its [values].
  const TakeOnLine(this.row, this.values);

  /// The row of the table, from 1.
  final int row;

  /// The values by the machine name of their column. An empty cell has none.
  final Map<String, String> values;

  /// The line as the server takes it: texts alone, the row number among them.
  Map<String, String> toRow() => {'line': '$row', ...values};
}

/// A cell of the table: where it stands and what it says.
class TakeOnCell {
  /// The cell in [row] and in the column with [title], which says [text].
  const TakeOnCell(this.row, this.title, this.text);

  /// The row of the table, from 1.
  final int row;

  /// The title of the column in the person's language.
  final String title;

  /// What the cell says; empty for a formula without a result.
  final String text;
}

/// A column of the table: the letter a spreadsheet shows over it, and its title there, empty when it has none.
typedef TakeOnColumn = ({String letter, String title});

/// A file that was read.
class TakeOnFile {
  /// The [lines] of one [kind], and what a person should hear about the file.
  const TakeOnFile({
    required this.kind,
    required this.name,
    required this.sha256,
    required this.lines,
    this.notes = const [],
    this.otherSheets = const [],
    this.readByFormat = const [],
  });

  /// What the lines are.
  final TakeOnKind kind;

  /// The name of the file.
  final String name;

  /// The fingerprint of its bytes, in hex.
  final String sha256;

  /// The lines with a value, in the order of the table.
  final List<TakeOnLine> lines;

  /// The rows that were not read because they are notes or repeat the headings.
  final List<int> notes;

  /// The other visible sheets of the workbook that hold something: they were not read.
  final List<String> otherSheets;

  /// The numbers like 1.234 that nothing in the file explains: they were read as the person's own format reads them.
  final List<TakeOnCell> readByFormat;
}

/// Why a file cannot be read. The case and its details, never a text for a person.
sealed class TakeOnProblem implements TypedRefusal {
  const TakeOnProblem();
}

/// Neither a workbook nor a text with columns: a picture, a PDF, a web page, a document.
class TakeOnNoTable extends TakeOnProblem {
  /// The refusal.
  const TakeOnNoTable();
}

/// A workbook of Excel up to 2003, or one behind a password.
class TakeOnOldOrLocked extends TakeOnProblem {
  /// The refusal.
  const TakeOnOldOrLocked();
}

/// A workbook or a text that breaks off or contradicts itself.
class TakeOnDamaged extends TakeOnProblem {
  /// The refusal.
  const TakeOnDamaged();
}

/// More bytes, rows or columns than the reader takes.
class TakeOnTooLarge extends TakeOnProblem {
  /// The refusal.
  const TakeOnTooLarge();
}

/// A text in an alphabet of its own time, as programs before Windows wrote it: its accents cannot be told apart.
class TakeOnUnknownLetters extends TakeOnProblem {
  /// The refusal.
  const TakeOnUnknownLetters();
}

/// A quote that opens in [row] and is never closed.
class TakeOnOpenQuote extends TakeOnProblem {
  /// The refusal of the text from [row] on.
  const TakeOnOpenQuote(this.row);

  /// The row in which it opens.
  final int row;
}

/// The headings do not name the columns of this kind. Everything that is wrong with them, so that it is repaired once.
class TakeOnHeadings extends TakeOnProblem {
  /// The refusal of the headings in [row].
  const TakeOnHeadings(this.row, {required this.unknown, required this.repeated, required this.missing});

  /// The row of the headings.
  final int row;

  /// The columns this kind does not have, also one with values and no title.
  final List<TakeOnColumn> unknown;

  /// The columns that name one column of the kind a second time.
  final List<TakeOnColumn> repeated;

  /// The title of the column the file cannot be without, when it is not there.
  final String? missing;
}

/// Some numbers have a decimal comma, some a decimal point, and others like 1.234 could be either.
class TakeOnMixedDecimals extends TakeOnProblem {
  /// The refusal, with the cells of each sort.
  const TakeOnMixedDecimals({required this.points, required this.commas, required this.open});

  /// The numbers with a decimal point.
  final List<TakeOnCell> points;

  /// The numbers with a decimal comma.
  final List<TakeOnCell> commas;

  /// The numbers that could be read either way.
  final List<TakeOnCell> open;
}

/// Why the content of a cell is not what the person means.
enum TakeOnCellProblem {
  /// A formula whose result is not in the file.
  noResult,

  /// A formula that went wrong, where its #N/A would become a name or a number of a customer.
  error,

  /// A long number the spreadsheet cut to fifteen digits, or wrote as 4.00638E+12.
  digitsLost,
}

/// Cells whose content is lost in the file itself.
class TakeOnLostCells extends TakeOnProblem {
  /// The refusal, with all of the [cells].
  const TakeOnLostCells(this.cells);

  /// The cells and what is wrong with each.
  final List<(TakeOnCell, TakeOnCellProblem)> cells;
}

/// No line under the headings, or nothing at all.
class TakeOnEmpty extends TakeOnProblem {
  /// The refusal; [otherSheets] are the visible sheets that do hold something.
  const TakeOnEmpty({this.otherSheets = const []});

  /// The names of the sheets the person may have meant.
  final List<String> otherSheets;
}
