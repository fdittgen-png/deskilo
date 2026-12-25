// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What became of a file, in words: every state, the counts that are 0 left out, and what this build does not know.
import 'package:deskilo/features/take_on/domain/take_on_batch.dart';
import 'package:deskilo/features/take_on/domain/take_on_kind.dart';
import 'package:deskilo/features/take_on/presentation/take_on_batch_text.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

const _checked = TakeOnCounts(rows: 1195, accepted: 1180, refused: 15);

/// A file in [state] with [counts].
TakeOnBatch _file(TakeOnState state, TakeOnCounts counts, {int? waiting}) => TakeOnBatch(
  id: 'b',
  kind: TakeOnKind.items,
  fileName: 'items.xlsx',
  state: state,
  counts: counts,
  broughtAt: DateTime.utc(2026, 12, 20),
  waiting: waiting,
);

void main() {
  final cases = <(TakeOnBatch, String)>[
    (_file(TakeOnState.staged, const TakeOnCounts(rows: 0)), 'Not checked to the end'),
    (_file(TakeOnState.staged, const TakeOnCounts(rows: 1200, accepted: 200)), 'Not checked to the end'),
    (_file(TakeOnState.staged, _checked), 'Checked, nothing added yet: 1,180 can be added, 15 refused'),
    (
      _file(TakeOnState.staged, const TakeOnCounts(rows: 3, refused: 2, known: 1)),
      'Checked, nothing added yet: 2 refused, 1 was there already',
    ),
    (_file(TakeOnState.applying, _checked, waiting: 780), 'Adding stopped, 780 lines still wait'),
    (_file(TakeOnState.applying, _checked, waiting: 1), 'Adding stopped, 1 line still waits'),
    (_file(TakeOnState.applying, _checked), 'Adding stopped, some lines still wait'),
    (_file(TakeOnState.applying, _checked, waiting: 0), '1,180 added, 15 refused'),
    (
      _file(TakeOnState.applied, const TakeOnCounts(rows: 1200, accepted: 1180, refused: 15, known: 5)),
      '1,180 added, 15 refused, 5 were there already',
    ),
    (_file(TakeOnState.applied, const TakeOnCounts(rows: 5, known: 5)), '5 were there already'),
    (_file(TakeOnState.applied, const TakeOnCounts(rows: 0)), 'Nothing was added'),
    (_file(TakeOnState.undoing, _checked), 'Taking back stopped'),
    (_file(TakeOnState.undone, _checked), 'Taken back'),
    (_file(TakeOnState.unknown, _checked), 'This version of the app does not know how far this file is'),
  ];

  test('every state has its case', () {
    expect({for (final (file, _) in cases) file.state}, TakeOnState.values.toSet());
  });

  for (final (file, words) in cases) {
    test('${file.state.name} with ${file.counts}, waiting ${file.waiting}: $words', () {
      expect(takeOnBatchText(AppLocalizationsEn(), file, NumberFormat.decimalPattern('en').format), words);
    });
  }
}
