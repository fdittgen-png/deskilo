// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a line and its button: beside each other, the button under the words where they would have too little room,
// and beside the first part of words that go on far below it. What the words open is the whole line.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart';

const _words = Key('words'), _button = Key('button');

Future<void> _pump(
  WidgetTester tester, {
  required double width,
  double wordsHeight = 56,
  double buttonWidth = 100,
  double? first,
  double? least,
  double textScale = 1,
  TextDirection direction = TextDirection.ltr,
}) async {
  tester.view
    ..physicalSize = Size(width, 600)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final words = LineInk(onTap: () {}, child: SizedBox(key: _words, height: wordsHeight));
  final button = SizedBox(key: _button, width: buttonWidth, height: 48);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: Directionality(textDirection: direction, child: child!),
      ),
      home: Material(
        child: Align(
          alignment: AlignmentDirectional.topStart,
          child: InkLine(
            child: least == null
                ? WordsAndButton(first: first, words: words, button: button)
                : WordsAndButton(first: first, least: least, words: words, button: button),
          ),
        ),
      ),
    ),
  );
}

void main() {
  for (final direction in TextDirection.values) {
    testWidgets('beside each other, the button at the end and in the middle of the words, ${direction.name}', (
      tester,
    ) async {
      await _pump(tester, width: 400, wordsHeight: 80, direction: direction);
      final words = tester.getRect(find.byKey(_words)), button = tester.getRect(find.byKey(_button));
      final leftwards = direction == TextDirection.rtl;
      expect((words.width, button.width), (300, 100));
      expect(leftwards ? button.left : button.right, leftwards ? 0 : 400);
      expect(words.overlaps(button), isFalse);
      expect(button.center.dy, words.center.dy);
    });
  }

  testWidgets('the button goes below where it would leave the words less than they need, large letters earlier', (
    tester,
  ) async {
    Future<bool> below({required double width, double textScale = 1}) async {
      await _pump(tester, width: width, textScale: textScale);
      return tester.getRect(find.byKey(_button)).top >= tester.getRect(find.byKey(_words)).bottom;
    }

    expect(await below(width: 332), isFalse, reason: '232 for the words');
    expect(await below(width: 331), isTrue);
    expect(await below(width: 400), isFalse);
    expect(await below(width: 400, textScale: 1.5), isTrue);
  });

  testWidgets('a few words need less room beside their button than those of a line, and more with large letters', (
    tester,
  ) async {
    Future<bool> below({required double width, double textScale = 1}) async {
      await _pump(tester, width: width, least: 120, textScale: textScale);
      return tester.getRect(find.byKey(_button)).top >= tester.getRect(find.byKey(_words)).bottom;
    }

    expect(await below(width: 220), isFalse, reason: '120 for the words');
    expect(await below(width: 219), isTrue);
    expect(await below(width: 220, textScale: 1.5), isTrue);
  });

  testWidgets('words that go on far below keep the button beside their first part', (tester) async {
    await _pump(tester, width: 400, wordsHeight: 300, first: 56);
    expect(tester.getRect(find.byKey(_button)).center.dy, 28);
    await _pump(tester, width: 400, wordsHeight: 300);
    expect(tester.getRect(find.byKey(_button)).center.dy, 150);
  });

  testWidgets('the ink of the words covers the line; without a line it covers the words', (tester) async {
    Rect lit() {
      final ink = find.byType(LineInk);
      return tester.widget<LineInk>(ink).getRectCallback(tester.renderObject<RenderBox>(ink))();
    }

    await _pump(tester, width: 400);
    expect(lit(), const Rect.fromLTWH(0, 0, 400, 56));
    await _pump(tester, width: 400, direction: TextDirection.rtl);
    expect(lit(), const Rect.fromLTWH(-100, 0, 400, 56), reason: 'the button stands before the words');
    await _pump(tester, width: 300);
    expect(lit(), const Rect.fromLTWH(0, 0, 300, 104), reason: 'the button stands below');
    await tester.pumpWidget(
      MaterialApp(
        home: Material(child: Center(child: LineInk(onTap: () {}, child: const SizedBox(width: 80, height: 40)))),
      ),
    );
    expect(lit(), const Rect.fromLTWH(0, 0, 80, 40));
  });
}
