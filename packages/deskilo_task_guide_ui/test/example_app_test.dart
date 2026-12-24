// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The example records its own task, makes a guide of it and is led through it
// again: both packages in one app, with nothing of DesKilo in it.

import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:deskilo_task_recording/deskilo_task_recording.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../example/shelf.dart';
import '../example/shelf_app.dart';
import '../example/shelf_catalogue.dart';

/// Finds the control with [key].
Finder _at(String key) => find.byKey(ValueKey(key));

/// Shows a new app, on a screen where the pane covers no control.
Future<Shelf> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final shelf = Shelf();
  await tester.pumpWidget(ShelfApp(shelf: shelf));
  await tester.pumpAndSettle();
  return shelf;
}

/// Taps the control with [key] and lets the app come to rest.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(_at(key));
  await tester.pumpAndSettle();
}

/// Types [text] as the title and says on the keyboard that it is done.
Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(_at('book-title'), text);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

/// Adds a book with the recorder on: the first try has only blanks for a title.
Future<TaskRecording> _record(
  WidgetTester tester,
  Shelf shelf, {
  required bool values,
}) async {
  await _tap(tester, 'recording-start');
  await _tap(tester, values ? 'recording-with-values' : 'recording-without-values');
  await _tap(tester, 'book-add');
  await _type(tester, '  ');
  await _tap(tester, 'book-lent');
  await _tap(tester, 'book-save');
  expect(find.text(ShelfText.titleMissing), findsOneWidget);
  await _type(tester, 'Dune');
  await _tap(tester, 'book-save');
  await _tap(tester, 'recording-indicator-stop');
  expect(shelf.books.value.single, const Book('Dune', lent: true));
  return shelf.recorder.snapshot!;
}

/// The guide of the task, recorded in an app of its own. The switch is a step
/// only where its state is kept, so the recording is one with what is entered.
Future<TaskGuide> _guide(WidgetTester tester) async {
  final shelf = await _open(tester);
  final guide = compileGuide(
    await _record(tester, shelf, values: true),
    registry: shelfRegistry,
    pages: const ShelfPages(),
  );
  await tester.pumpWidget(const SizedBox());
  return guide;
}

/// The guide stands at its step [number], with its ring on the control [key].
Future<void> _expectRing(
  WidgetTester tester,
  Shelf shelf,
  int number,
  String key,
) async {
  await tester.pump(controlSearchPause);
  await tester.pumpAndSettle();
  final run = shelf.session.state.value.run!;
  expect(run.guide.steps.indexOf(run.current!) + 1, number);
  expect(
    tester.widget<GuideAttention>(find.byType(GuideAttention)).target,
    tester.getRect(_at(key)),
  );
}

/// The guide says why the book was not kept, and still waits for the command.
void _expectRefused(Shelf shelf) {
  final run = shelf.session.state.value.run!;
  expect(shelf.books.value, isEmpty);
  expect(run.state, GuideRunState.running);
  expect(run.statusOf('g7'), GuideStepStatus.pending);
  expect(find.text(ShelfText.titleMissing), findsOneWidget);
  expect(find.text(ShelfText.afterRefusal), findsOneWidget);
}

/// The guide was followed to its end and every step was seen.
void _expectEnd(Shelf shelf) {
  final run = shelf.session.state.value.run!;
  expect(shelf.books.value.single, const Book('Dune', lent: true));
  expect(run.state, GuideRunState.completed);
  expect(run.leftOut, 0);
  expect(find.text(ShelfText.guideCompleted), findsOneWidget);
}

void main() {
  test('the catalogue of the example is sound', () {
    expect(shelfRegistry.problems({'label'}), isEmpty);
  });

  testWidgets('the task becomes a guide without the save that was refused', (
    tester,
  ) async {
    final guide = await _guide(tester);
    expect(
      [for (final s in guide.steps) (s.action, s.target, s.destination)],
      [
        ('shelf.tap', 'book-add', shelfPage),
        ('shelf.open', bookPage, bookPage),
        ('shelf.fill', 'book-title', bookPage),
        ('shelf.tap', 'book-lent', bookPage),
        ('shelf.fill', 'book-title', bookPage),
        ('shelf.tap', 'book-save', bookPage),
        ('shelf.command', 'save', bookPage),
        ('shelf.open', shelfPage, shelfPage),
      ],
    );
    expect(guide.steps[6].expectedOutcomes, {'shelf.kept'});
  });

  testWidgets('what was typed is in the recording only where it was chosen', (
    tester,
  ) async {
    final shelf = await _open(tester);
    final plain = await _record(tester, shelf, values: false);
    expect(plain.completeness, Completeness.complete);
    expect(encodeRecordingText(plain), isNot(contains('Dune')));
    expect(plain.steps.every((s) => s.values == StepValues.none), isTrue);
    expect(shelf.recordings.kept.single.steps, plain.steps);

    await tester.pumpWidget(const SizedBox());
    final chosen = await _open(tester);
    final full = await _record(tester, chosen, values: true);
    expect(encodeRecordingText(full), contains('Dune'));
  });

  testWidgets('a pointer follows the guide to its end', (tester) async {
    final guide = await _guide(tester);
    final shelf = await _open(tester);
    shelf.session.offered.value = guide;
    await tester.pumpAndSettle();
    await _tap(tester, 'guide-start');

    await _expectRing(tester, shelf, 1, 'book-add');
    await _tap(tester, 'book-add');
    await _expectRing(tester, shelf, 3, 'book-title');
    await _type(tester, 'Dune');
    await _expectRing(tester, shelf, 4, 'book-lent');
    await _tap(tester, 'book-lent');
    await _expectRing(tester, shelf, 5, 'book-title');

    await tester.enterText(_at('book-title'), '');
    await _tap(tester, 'book-save');
    _expectRefused(shelf);
    await tester.enterText(_at('book-title'), 'Dune');
    await _tap(tester, 'book-save');
    _expectEnd(shelf);

    await _tap(tester, 'guide-host-close');
    expect(find.byType(GuidePane), findsNothing);
  });

  testWidgets('a keyboard follows the guide to its end', (tester) async {
    /// Goes with Tab to the control [key], as somebody without a pointer.
    Future<void> tabTo(String key) async {
      for (var i = 0; i < 30; i++) {
        final focus = FocusManager.instance.primaryFocus?.context;
        if (focus != null &&
            find
                .descendant(
                  of: _at(key),
                  matching: find.byElementPredicate((e) => e == focus),
                  matchRoot: true,
                )
                .evaluate()
                .isNotEmpty) {
          return;
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      fail('no way to $key by Tab');
    }

    /// Goes to the control [key] and presses it.
    Future<void> press(String key) async {
      await tabTo(key);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
    }

    /// Goes to the title and types [text]; the next Tab leaves the field.
    Future<void> type(String text) async {
      await tabTo('book-title');
      tester.testTextInput.enterText(text);
      await tester.pump();
    }

    final guide = await _guide(tester);
    final shelf = await _open(tester);
    shelf.session.offered.value = guide;
    await tester.pumpAndSettle();
    await press('guide-start');

    await _expectRing(tester, shelf, 1, 'book-add');
    await press('book-add');
    await _expectRing(tester, shelf, 3, 'book-title');
    await type('Dune');
    await tabTo('book-lent');
    await _expectRing(tester, shelf, 4, 'book-lent');
    await press('book-lent');
    await _expectRing(tester, shelf, 5, 'book-title');

    await type('');
    await press('book-save');
    _expectRefused(shelf);
    await type('Dune');
    await press('book-save');
    _expectEnd(shelf);
  });

  testWidgets('typed text is asked about before the guide opens a page', (
    tester,
  ) async {
    final shelf = await _open(tester);
    await _tap(tester, 'book-add');
    shelf.session.follow(_addOnly);
    await tester.enterText(_at('book-title'), 'Dune');
    await tester.pumpAndSettle();

    await _tap(tester, 'guide-host-show-me');
    await _tap(tester, 'guide-leave-stay');
    expect(find.text('Dune'), findsOneWidget);
    await _tap(tester, 'guide-host-show-me');
    await _tap(tester, 'guide-leave-go');
    await _expectRing(tester, shelf, 1, 'book-add');
    shelf.session.close();
    await tester.pumpAndSettle();
  });
}

/// A guide of one step on the list: to add a book.
final _addOnly = TaskGuide(
  actionContractVersion: 1,
  title: null,
  steps: [
    GuideStep(
      id: 'g1',
      kind: GuideStepKind.perform,
      action: 'shelf.tap',
      target: 'book-add',
      destination: shelfPage,
    ),
  ],
);
