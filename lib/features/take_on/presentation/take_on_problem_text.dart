// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person hears about a chosen file before anything is sent: what is not read, how a number is read, and why a
// file cannot be read. And why handing a file over stopped.
import '../../../core/codes/dk_code.dart';
import '../../../core/failure/problem_report.dart';
import '../../../core/trace/guarded.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/take_on_batch.dart';
import '../domain/take_on_failure.dart';
import '../domain/take_on_file.dart';
import '../domain/take_on_numbers.dart';
import 'take_on_texts.dart';

/// How many cells, columns, rows or sheets are named before "and 12 more".
const _named = 10;

/// A sentence, and the cells, columns or sheets it is about.
typedef TakeOnSaid = ({String text, List<String> about});

/// Why a file cannot be read: what is wrong with it and what to do now, in the words of somebody who works in a
/// spreadsheet. At most ten cells are named in all, shared out among the sentences; [number] writes a count.
List<TakeOnSaid> takeOnProblemText(AppLocalizations l10n, TakeOnProblem problem, String Function(int) number) {
  TakeOnSaid only(String text) => (text: text, about: const []);
  return switch (problem) {
    TakeOnNoTable() => [only(l10n.takeOnNoTable)],
    TakeOnOldOrLocked() => [only(l10n.takeOnOldOrLocked)],
    TakeOnDamaged() => [only(l10n.takeOnDamaged)],
    TakeOnTooLarge() => [only(l10n.takeOnTooLarge)],
    TakeOnUnknownLetters() => [only(l10n.takeOnUnknownLetters)],
    TakeOnOpenQuote(:final row) => [only(l10n.takeOnOpenQuote('$row'))],
    TakeOnEmpty(otherSheets: []) => [only(l10n.takeOnNoLines)],
    TakeOnEmpty(:final otherSheets) => _shared(l10n, number, {l10n.takeOnNoLinesSheets: otherSheets}),
    TakeOnHeadings(:final row, :final unknown, :final repeated, :final missing) => [
      only(l10n.takeOnHeadings('$row')),
      ..._shared(l10n, number, {
        l10n.takeOnHeadingsMissing: [?missing],
        l10n.takeOnHeadingsUnknown: [for (final column in unknown) _columnText(l10n, column)],
        l10n.takeOnHeadingsRepeated: [for (final column in repeated) _columnText(l10n, column)],
      }),
    ],
    TakeOnMixedDecimals(:final points, :final commas, :final open) => [
      only(l10n.takeOnMixed),
      ..._shared(l10n, number, {
        l10n.takeOnMixedOpen: [for (final cell in open) _cellText(l10n, cell)],
        l10n.takeOnMixedPoints: [for (final cell in points) _cellText(l10n, cell)],
        l10n.takeOnMixedCommas: [for (final cell in commas) _cellText(l10n, cell)],
      }),
    ],
    TakeOnLostCells(:final cells) => _shared(l10n, number, {
      for (final sort in TakeOnCellProblem.values)
        switch (sort) {
          TakeOnCellProblem.noResult => l10n.takeOnLostNoResult,
          TakeOnCellProblem.error => l10n.takeOnLostError,
          TakeOnCellProblem.digitsLost => l10n.takeOnLostDigits,
        }: [
          for (final (cell, problem) in cells)
            if (problem == sort) _cellText(l10n, cell),
        ],
    }),
  };
}

/// The sentences of [parts] that are about something, each with the first of its entries and how many more there are.
List<TakeOnSaid> _shared(AppLocalizations l10n, String Function(int) number, Map<String, List<String>> parts) {
  final filled = [
    for (final MapEntry(:key, :value) in parts.entries)
      if (value.isNotEmpty) (key, value),
  ];
  return [
    for (final (text, about) in filled)
      (
        text: text,
        about: [
          ...about.take(_named ~/ filled.length),
          if (about.length - _named ~/ filled.length case final more when more > 0) l10n.takeOnAndMore(number(more)),
        ],
      ),
  ];
}

String _cellText(AppLocalizations l10n, TakeOnCell cell) => cell.text.isEmpty
    ? l10n.takeOnCellEmpty('${cell.row}', cell.title)
    : l10n.takeOnCellSays('${cell.row}', cell.title, cell.text);

String _columnText(AppLocalizations l10n, TakeOnColumn column) =>
    column.title.isEmpty ? l10n.takeOnColumnUntitled(column.letter) : l10n.takeOnColumnAt(column.letter, column.title);

/// What a person should hear about a [file] that was read: the rows and sheets that are not read, and how a number that
/// could be read two ways is read by the person's format [locale]. Nothing when there is nothing to say.
List<String> takeOnFileNotes(
  AppLocalizations l10n,
  TakeOnFile file, {
  required String locale,
  required String Function(int) number,
}) => [
  if (file.notes.isNotEmpty)
    l10n.takeOnReadNotes(file.notes.length, _list(l10n, [for (final row in file.notes) '$row'], number)),
  if (file.otherSheets.isNotEmpty)
    l10n.takeOnReadSheets(file.otherSheets.length, _list(l10n, file.otherSheets, number)),
  ..._numberNotes(l10n, file.readByFormat, locale: locale, number: number),
];

/// [entries] inside a sentence: the first ten, and how many more there are.
String _list(AppLocalizations l10n, List<String> entries, String Function(int) number) {
  final list = entries.take(_named).reduce(l10n.commaPair);
  final more = entries.length - _named;
  return more > 0 ? l10n.takeOnListMore(list, number(more)) : list;
}

/// How the numbers in [cells] are read, one sentence for those whose sign separates thousands and one for those whose
/// sign is the decimal one: in a German format 1.234 is the first sort and 1,234 the second.
List<String> _numberNotes(
  AppLocalizations l10n,
  List<TakeOnCell> cells, {
  required String locale,
  required String Function(int) number,
}) {
  final numbers = TakeOnNumbers(locale);
  final thousands = <(TakeOnCell, String)>[];
  final decimals = <TakeOnCell>[];
  for (final cell in cells) {
    final plain = numbers.read(cell.text.replaceFirst('%', '').trim()) ?? cell.text;
    plain.contains('.') ? decimals.add(cell) : thousands.add((cell, plain));
  }
  String place(TakeOnCell cell) => l10n.takeOnCellAt('${cell.row}', cell.title);
  return [
    if (thousands.firstOrNull case (final cell, final plain))
      l10n.takeOnReadThousands(thousands.length, number(thousands.length), cell.text, place(cell), plain),
    if (decimals.firstOrNull case final cell?)
      l10n.takeOnReadDecimals(decimals.length, number(decimals.length), cell.text, place(cell)),
  ];
}

/// Why a step with a file stopped, as a sentence with what to do now. [number] writes a count.
String takeOnFailureText(AppLocalizations l10n, TakeOnFailure failure, String Function(int) number) =>
    switch (failure) {
      TakeOnRefused(why: TakeOnRefusal.rowsTooMany, :final rows?, :final max?) => l10n.takeOnFileTooManyOf(
        number(rows),
        number(max),
      ),
      TakeOnRefused(:final why) => takeOnReasonText(
        l10n,
        TakeOnLineRefusal(code: DkCode.dkg11, field: why.field, reason: why.reason),
      ),
      TakeOnNotAllowed() => l10n.refusalPermission,
      // The app's own sentence says that nothing was sent. Here the answer may have been lost, and a repeat is safe.
      TakeOnNotReached() => l10n.takeOnNotReached,
      TakeOnNeverDone(:final open) => l10n.takeOnNeverDone(open, number(open)),
      TakeOnFailed(:final failure) => guardedFailureText(
        l10n,
        failure,
        otherwise: causeUnknown(l10n, l10n.kitCommitFailed),
      ),
    };
