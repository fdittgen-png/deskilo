// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4996 -- one test per rule of the line numbers of a quotation and a sales order (`line_numbering.dart`).
import 'package:deskilo/core/settings/setting_defaults.g.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/money/domain/line_numbering.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/domain/standalone_missing.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('the default series', () {
    test(
      'a new document numbers its lines step, 2 x step, ... with four digits',
      () {
        expect(defaultLineNumbers(3, 10), ['0010', '0020', '0030']);
        expect(defaultLineNumbers(2, 5), ['0005', '0010']);
      },
    );

    test('a line added at the end takes the last number plus the step', () {
      final r = insertLineNumber(['0010', '0020'], 2, step: 10)!;
      expect(r.numbers, ['0010', '0020', '0030']);
      expect(r.renumbered, isEmpty);
    });

    test('the step is the setting, the registry default until the business sets one', () {
      expect(lineNumberStep(null), SettingDefaults.quotesLineNumberStep);
      expect(SettingDefaults.quotesLineNumberStep, 10);
      final definition = SettingDefinition(
        key: lineNumberStepKey,
        type: SettingType.integer,
        defaultValue: 10,
        min: 1,
        max: 99,
        group: 'billing',
        scopes: {SettingScope.workspace},
      );
      final set = SettingsSet(
        {lineNumberStepKey: definition},
        {lineNumberStepKey: 5},
      );
      expect(lineNumberStep(set), 5);
      expect(
        insertLineNumber(['0005'], 1, step: lineNumberStep(set))!.numbers,
        ['0005', '0010'],
      );
    });
  });

  group('insert and move', () {
    test('an insert between two lines takes the midpoint, rounded down, and no other line changes', () {
      final r = insertLineNumber(['0010', '0020', '0030'], 1, step: 10)!;
      expect(r.numbers, ['0010', '0015', '0020', '0030']);
      expect(r.renumbered, isEmpty);
      expect(insertLineNumber(['0010', '0013'], 1, step: 10)!.numbers, [
        '0010',
        '0011',
        '0013',
      ]);
    });

    test('a line moved down takes the midpoint of its new neighbours', () {
      final r = moveLineNumber(['0010', '0020', '0030'], 0, 1, step: 10)!;
      expect(r.numbers, ['0020', '0025', '0030']);
      expect(r.renumbered, isEmpty);
    });

    test('a line moved up takes the midpoint of its new neighbours', () {
      final r = moveLineNumber(['0010', '0020', '0030'], 2, 1, step: 10)!;
      expect(r.numbers, ['0010', '0015', '0020']);
    });

    test('a line moved to the top takes half of the first line number', () {
      final r = moveLineNumber(['0010', '0020', '0030'], 2, 0, step: 10)!;
      expect(r.numbers, ['0005', '0010', '0020']);
    });

    test('a line moved to the end takes the last number plus the step', () {
      expect(
        moveLineNumber(['0010', '0020', '0030'], 0, 2, step: 10)!.numbers,
        ['0020', '0030', '0040'],
      );
    });

    test('a line that stays where it is keeps every number', () {
      expect(moveLineNumber(['0010', '0020'], 1, 1, step: 10)!.numbers, [
        '0010',
        '0020',
      ]);
    });
  });

  group('no room left', () {
    test('the following lines move up by one as far as the next gap, and the change is named', () {
      final r = insertLineNumber(
        ['0010', '0011', '0012', '0020'],
        1,
        step: 10,
      )!;
      expect(r.numbers, ['0010', '0011', '0012', '0013', '0020']);
      expect(r.renumbered, [
        (from: '0011', to: '0012'),
        (from: '0012', to: '0013'),
      ]);
    });

    test('at the top of a document that starts at 1', () {
      final r = moveLineNumber(
        ['0001', '0002', '0005', '0009'],
        3,
        0,
        step: 10,
      )!;
      expect(r.numbers, ['0001', '0002', '0003', '0005']);
      expect(r.renumbered, [
        (from: '0001', to: '0002'),
        (from: '0002', to: '0003'),
      ]);
    });

    test('at the end, past 9999, the lines before move down instead', () {
      final r = insertLineNumber(['9998', '9999'], 2, step: 10)!;
      expect(r.numbers, ['9997', '9998', '9999']);
      expect(r.renumbered, [
        (from: '9998', to: '9997'),
        (from: '9999', to: '9998'),
      ]);
      expect(insertLineNumber(['9990'], 1, step: 10)!.numbers, [
        '9990',
        '9995',
      ]);
    });

    test('a document with every number taken has none left', () {
      expect(insertLineNumber(['0001', '0002'], 1, step: 1)!.numbers, [
        '0001',
        '0002',
        '0003',
      ]);
      final full = [for (var i = 1; i <= lineNumberMax; i++) lineNumberText(i)];
      expect(insertLineNumber(full, 3, step: 10), isNull);
    });
  });

  group('a typed number', () {
    test('is refused when it is not digits', () {
      expect(lineNumberProblem('', const []), LineNumberProblem.notDigits);
      expect(lineNumberProblem('1a', const []), LineNumberProblem.notDigits);
      expect(lineNumberProblem('-5', const []), LineNumberProblem.notDigits);
      expect(lineNumberProblem('1.5', const []), LineNumberProblem.notDigits);
    });

    test('is refused when it is not 1 to 9999 in four digits at most', () {
      expect(lineNumberProblem('0', const []), LineNumberProblem.outOfRange);
      expect(lineNumberProblem('0000', const []), LineNumberProblem.outOfRange);
      expect(
        lineNumberProblem('10000', const []),
        LineNumberProblem.outOfRange,
      );
      expect(
        lineNumberProblem('00007', const []),
        LineNumberProblem.outOfRange,
      );
    });

    test('is refused when its value is taken, leading zeros or not', () {
      expect(lineNumberProblem('0007', const ['007']), LineNumberProblem.taken);
      expect(
        lineNumberProblem('7', const ['0010', '0007']),
        LineNumberProblem.taken,
      );
      expect(lineNumberProblem('008', const ['007']), isNull);
    });

    test('is kept exactly as typed and sorts by its value', () {
      expect(lineNumberValue('007'), 7);
      expect(lineNumberValue('0010'), 10);
      final numbers = ['0010', '007', '9', '0150'];
      expect(
        [for (final i in lineNumberOrder(numbers)) numbers[i]],
        ['007', '9', '0010', '0150'],
      );
    });
  });

  test('renumber sets every line back to the series', () {
    expect(renumberLines(4, 10), ['0010', '0020', '0030', '0040']);
    expect(renumberLines(2, 25), ['0025', '0050']);
  });

  test('a line keeps its number exactly through the wire: the order made from a quote keeps it', () {
    const line = StandaloneLine(
      description: 'Desk',
      quantity: '1',
      unitCode: 'day',
      unitLabel: 'day',
      unitPrice: '30',
      lineNo: '007',
    );
    final wire = line.toWire();
    expect(wire['line_no'], '007');
    final back = StandaloneLine.fromJson(
      JsonReader(wire, context: 'order line'),
    );
    expect(back.lineNo, '007');
    expect(back.withLineId('x').lineNo, '007');
    expect(line.copyWith(description: 'Office').lineNo, '007');
  });

  test(
    'the server names the same three reasons, read as the line\'s own facts',
    () {
      expect(
        standaloneLineMissing('line_2_line_no_taken')?.fact,
        StandaloneLineFact.lineNoTaken,
      );
      expect(
        standaloneLineMissing('line_1_line_no_digits')?.fact,
        StandaloneLineFact.lineNoDigits,
      );
      expect(
        standaloneLineMissing('line_1_line_no_range')?.fact,
        StandaloneLineFact.lineNoRange,
      );
    },
  );
}
