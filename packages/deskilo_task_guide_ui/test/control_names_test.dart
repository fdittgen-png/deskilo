// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a control is named, and which mounted control a name means.

import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The names of an invented app.
final _names = ControlNames(
  exact: {'save', 'row-all'},
  patterns: ['row-{}', 'row-{}-open', '{}-{}-x'],
  unnamed: 'no-name',
);

/// A box with [key], so that it can be told from others by [text].
Widget _control(String key, String text) => SizedBox(
  key: ValueKey(key),
  width: 40,
  height: 20,
  child: Text(text),
);

/// The words inside the only control called [target].
String? _textIn(WidgetTester tester, String target) {
  final found = controlNamed(target, _names);
  if (found == null) return null;
  String? text;
  walkElements((e) {
    text = textOfWidget(e.widget);
    return text == null;
  }, from: found);
  return text;
}

void main() {
  test("the recorder's own controls are told by how their keys begin", () {
    final names = ControlNames(
      exact: {'save'},
      patterns: [],
      unnamed: 'no-name',
      ownPrefixes: ['guide-'],
    );
    expect(names.isOwn('guide-next'), isTrue);
    expect(names.isOwn('save'), isFalse);
    expect(names.isOwn(null), isFalse);
    expect(_names.isOwn('guide-next'), isFalse);
  });

  test('a key is its own name, its longest pattern, or has no name', () {
    expect(_names.nameOf('save'), 'save');
    expect(_names.nameOf('row-all'), 'row-all');
    expect(_names.nameOf('row-7'), 'row-{}');
    expect(_names.nameOf('row-7-open'), 'row-{}-open');
    expect(_names.nameOf('a-b-x'), '{}-{}-x');
    for (final none in ['row-', '-b-x', 'typed by somebody', '', null]) {
      expect(_names.nameOf(none), 'no-name', reason: '$none');
    }
  });

  testWidgets('a control is found by the pattern its key fits', (tester) async {
    await tester.pumpWidget(MaterialApp(home: _control('row-7', 'seven')));
    expect(_textIn(tester, 'row-{}'), 'seven');
    expect(controlsNamed('save', _names), isEmpty);
  });

  testWidgets('of two only those a person sees count', (tester) async {
    Future<void> show(Widget second) => tester.pumpWidget(
      MaterialApp(
        home: Stack(
          children: [
            Positioned(left: 0, top: 0, child: _control('save', 'seen')),
            second,
          ],
        ),
      ),
    );
    final other = _control('save', 'other');
    await show(Positioned(left: -500, top: 0, child: other));
    expect(_textIn(tester, 'save'), 'seen');
    await show(Positioned(left: 0, top: 90, child: Opacity(opacity: 0, child: other)));
    expect(_textIn(tester, 'save'), 'seen');
    await show(Positioned(left: 0, top: 90, child: other));
    expect(controlsNamed('save', _names), hasLength(2));
    expect(controlNamed('save', _names), isNull);
  });

  testWidgets('a control below the page on top is not meant', (tester) async {
    await tester.pumpWidget(MaterialApp(home: _control('save', 'below')));
    expect(controlNamed('save', _names), isNotNull);
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(MaterialPageRoute<void>(builder: (_) => const Placeholder()))
        .ignore();
    await tester.pumpAndSettle();
    expect(controlNamed('save', _names), isNull);
  });

  testWidgets('a watch follows, says "gone", and comes to rest', (
    tester,
  ) async {
    final top = ValueNotifier<double?>(0);
    addTearDown(top.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder(
          valueListenable: top,
          builder: (_, at, _) => Stack(
            children: [
              if (at != null)
                Positioned(left: 0, top: at, child: _control('save', 'it')),
            ],
          ),
        ),
      ),
    );
    var searches = 0;
    final watch = ControlWatch(
      names: _names,
      layerOf: () => tester.renderObject(find.byType(Stack).first),
      isHere: () => true,
      isAwaited: () => false,
      onLooked: () => searches++,
    );
    watch.follow('save');
    top.value = 10;
    await tester.pump();
    expect(watch.place.value?.top, 10);
    // The place keeps up with every frame, the search does not.
    for (var i = 0; i < 9; i++) {
      top.value = 11.0 + i;
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(watch.place.value?.top, 19);
    expect(searches, 1);
    await tester.pump(controlSearchPause);
    expect(searches, 2);

    top.value = null;
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump(controlSearchPause);
    expect(watch.missing, isTrue);
    expect(watch.place.value, isNull);
    watch.dispose();
  });
}
