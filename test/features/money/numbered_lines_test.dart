// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4996 -- a quotation's or an order's lines while they are composed: the draft numbers them by the step, adds,
// moves and renumbers through the domain's rules, names the lines a move renumbered, refuses a taken number, and gives
// the forms back their identities by number when the server answers them in the order of their numbers.
import 'package:deskilo/features/money/domain/line_numbering.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/standalone/document_composer.dart';
import 'package:deskilo/features/money/presentation/standalone/numbered_lines.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_form.dart';
import 'package:flutter_test/flutter_test.dart';

StandaloneLine _line(String description, {String? no, String? id}) =>
    StandaloneLine(
      description: description,
      quantity: '1',
      unitCode: 'hour',
      unitLabel: 'h',
      unitPrice: '10',
      lineNo: no,
      lineId: id,
    );

List<String> _numbers(CommercialDocumentDraft d) => [
  for (final l in d.lines) l.lineNo.text,
];
List<String> _descriptions(CommercialDocumentDraft d) => [
  for (final l in d.lines) l.description.text,
];

void main() {
  test('a new document numbers its first line by the step; a line added takes the next', () {
    final d = CommercialDocumentDraft()..startNumbering(10);
    addTearDown(d.dispose);
    expect(_numbers(d), ['0010']);
    d
      ..addLine()
      ..addLine();
    expect(_numbers(d), ['0010', '0020', '0030']);
  });

  test(
    'a saved draft keeps its numbers as typed and stands in their order',
    () {
      final d = CommercialDocumentDraft()
        ..replaceLines([
          _line('Late', no: '0150'),
          _line('Early', no: '007'),
          _line('Unnumbered'),
        ])
        ..startNumbering(10);
      addTearDown(d.dispose);
      expect(_numbers(d), ['007', '0150', '0160']);
      expect(_descriptions(d), ['Early', 'Late', 'Unnumbered']);
    },
  );

  test('moving a line takes the midpoint; with no room the next lines move and are named', () {
    final d = CommercialDocumentDraft()
      ..replaceLines([
        _line('A', no: '0010'),
        _line('B', no: '0011'),
        _line('C', no: '0012'),
        _line('D', no: '0020'),
      ])
      ..startNumbering(10);
    addTearDown(d.dispose);
    expect(d.moveLine(3, -1), isTrue);
    expect(_descriptions(d), ['A', 'B', 'D', 'C']);
    expect(_numbers(d), ['0010', '0011', '0012', '0013']);
    expect(d.renumbered, [(from: '0012', to: '0013')]);
    expect(
      d.moveLine(0, -1),
      isFalse,
      reason: 'the first line has nowhere up to go',
    );
    d.renumber();
    expect(_numbers(d), ['0010', '0020', '0030', '0040']);
    expect(d.renumbered, isEmpty);
  });

  test(
    'a typed number another line holds by value is refused and blocks a move',
    () {
      final d = CommercialDocumentDraft()
        ..replaceLines([_line('A', no: '0010'), _line('B', no: '0020')])
        ..startNumbering(10);
      addTearDown(d.dispose);
      d.lines[1].lineNo.text = '010';
      expect(d.problemAt(1), LineNumberProblem.taken);
      expect(d.hasNumberProblem, isTrue);
      expect(d.moveLine(1, -1), isFalse);
      d.lines[1].lineNo.text = '1a';
      expect(d.problemAt(1), LineNumberProblem.notDigits);
      d.lines[1].lineNo.text = '005';
      expect(d.hasNumberProblem, isFalse);
      expect(_numbers(d), ['0010', '005']);
    },
  );

  test(
    'the identities come back by number, whatever order the server answers in',
    () {
      final forms = [
        StandaloneLineForm(from: _line('A', no: '0020')),
        StandaloneLineForm(from: _line('B', no: '007')),
      ];
      addTearDown(() {
        for (final f in forms) {
          f.dispose();
        }
      });
      final saved = [
        _line('B', no: '007', id: 'id-b'),
        _line('A', no: '0020', id: 'id-a'),
      ];
      expect(takeLineIdsByNumber(forms, saved), isTrue);
      expect([for (final f in forms) f.lineId], ['id-a', 'id-b']);
    },
  );
}
