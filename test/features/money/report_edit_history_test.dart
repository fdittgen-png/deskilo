// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The draft of the report editor: the history sees every part of it, and the texts of an imported layout come and go with
// the import, except where somebody has written over them.
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/presentation/report_edit_history.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a change of any part is a step: a band, the strip of page 2, the layout', () {
    final at = DateTime.utc(2026, 12, 24);
    final history = ReportEditHistory(const ReportDraft())
      ..push(const ReportDraft(bands: ReportBands(continuation: 'S')), at: at, step: true)
      ..push(const ReportDraft(bands: ReportBands(continuation: 'S'), layout: 'L'), at: at, step: true)
      ..push(const ReportDraft(bands: ReportBands(continuation: 'S'), layout: 'L'), at: at, step: true);
    expect(history.length, 3);
    expect(history.undo().layout, '');
    expect(history.undo().bands.continuation, '');
  });

  test('the texts of an import are taken back and brought again', () {
    const present = {'greeting': 'Hello', 'bank': 'A'};
    const before = ReportDraft();
    final after = before.withLayout('L', brought: {'greeting': 'Dear all', 'bank': 'A', 'season': 'Winter'}, present: present);
    final merged = after.bringTexts(present, earlier: before);
    expect(merged, {'greeting': 'Dear all', 'bank': 'A', 'season': 'Winter'});
    expect(after.takeTextsBack(merged, earlier: before), present);
  });

  test('a text that was changed after the import stays when the import is taken back', () {
    const before = ReportDraft();
    final after = before.withLayout('L', brought: {'greeting': 'Dear all', 'season': 'Winter'});
    expect(after.takeTextsBack({'greeting': 'My own', 'season': 'Winter'}, earlier: before), {'greeting': 'My own'});
  });

  test('of two imports the later one is taken back alone', () {
    const start = ReportDraft();
    final first = start.withLayout('1', brought: {'greeting': 'One'});
    final second = first.withLayout('2', brought: {'greeting': 'Two'}, present: {'greeting': 'One'});
    expect(second.takeTextsBack({'greeting': 'Two'}, earlier: first), {'greeting': 'One'});
    expect(first.takeTextsBack({'greeting': 'One'}, earlier: start), isEmpty);
  });
}
