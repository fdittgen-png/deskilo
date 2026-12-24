// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the capture makes of what a person does in the example app, on a page
// with controls of every kind: steps with the names of the controls, and never
// a word somebody typed as a name.

import 'dart:async';

import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:deskilo_task_recording/deskilo_task_recording.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../example/shelf.dart';
import '../example/shelf_app.dart';
import '../example/shelf_catalogue.dart';

/// Remembers what the capture could not note.
class _HeardLog implements TaskLog {
  /// The messages, in order.
  final List<String> messages = [];

  @override
  void warn(String message, {Object? error, StackTrace? stackTrace}) =>
      messages.add(message);
}

/// Follows a guide: remembers what it was told, in order.
class _HeardFollower implements ControlFollower {
  /// Each step and each result, as one word.
  final List<String> heard = [];

  /// Fails at every step while set.
  bool broken = false;

  @override
  void step(String action, {String? target}) {
    if (broken) throw StateError('deaf');
    heard.add(target == null ? action : '$action $target');
  }

  @override
  void Function(String outcome)? attempt(String action, {String? target}) {
    heard.add('$action $target?');
    return (outcome) => heard.add('$action $target $outcome');
  }
}

/// The example with a first page that has a control of every kind, and with a
/// follower and a private page a test can set.
class _Shelf extends Shelf {
  _Shelf._(this.heard) : super(log: heard);

  /// A shelf whose log can be read.
  factory _Shelf() => _Shelf._(_HeardLog());

  /// What went wrong without the app noticing.
  final _HeardLog heard;

  /// The guide that listens; null while there is none.
  _HeardFollower? listener;

  /// Whether the page on top is none of the recorder's business.
  bool private = false;

  /// How often the buttons did their work.
  int pressed = 0;

  /// The state of the switch.
  final ValueNotifier<bool> lent = ValueNotifier(false);

  @override
  ControlFollower? get follower => listener;
  @override
  bool get protectedNow => private;

  /// The steps kept so far.
  List<RecordedStep> get steps => recorder.snapshot?.steps ?? const [];

  /// Shows the app.
  Future<void> show(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: messenger,
        navigatorObservers: [navigator, WindowObserver(capture.windowChanged)],
        builder: (_, child) => ShelfLayers(shelf: this, child: child!),
        routes: {
          shelfPage: _controls,
          bookPage: (_) => BookFormPage(shelf: this),
        },
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Something to press, to switch, to fill in and to open.
  Widget _controls(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: Column(
      children: [
        TextButton(
          key: const ValueKey('book-add'),
          onPressed: () => pressed++,
          child: const Text('Add a book'),
        ),
        TextButton(onPressed: () => pressed++, child: const Text('for Anna')),
        ValueListenableBuilder(
          valueListenable: lent,
          builder: (_, on, _) => SwitchListTile(
            key: const ValueKey('book-lent'),
            value: on,
            onChanged: (next) => lent.value = next,
          ),
        ),
        TextField(
          key: const ValueKey('book-title'),
          onSubmitted: (title) => save(Book(title, lent: false)),
        ),
        TextButton(
          key: const ValueKey('book-save'),
          onPressed: () => save(const Book('', lent: false)),
          child: const Text('Save'),
        ),
        const TextField(key: ValueKey('mail')),
        const TextField(key: ValueKey('hall-7')),
        TextButton(
          key: const ValueKey('ask'),
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => const SizedBox.shrink(),
          ),
          child: const Text('?'),
        ),
      ],
    ),
  );
}

/// Finds the control with [key].
Finder _at(String key) => find.byKey(ValueKey(key));

/// Types [text] into the field [key] and leaves it.
Future<void> _fill(WidgetTester tester, String key, String text) async {
  await tester.enterText(_at(key), text);
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

/// A step as a test reads it: what was done, to what, on which page.
(String?, String?, String?) _what(RecordedStep step) =>
    (step.action, step.target, step.page);

void main() {
  testWidgets('a tap is a step with the name and the words of its control', (
    tester,
  ) async {
    final shelf = _Shelf();
    await shelf.show(tester);
    await shelf.record(values: false);
    await tester.tap(_at('book-add'));
    await tester.pumpAndSettle();
    expect(shelf.pressed, 1);
    expect(shelf.steps.map(_what), [('shelf.tap', 'book-add', shelfPage)]);
    expect(shelf.steps.single.payload.values, {'label': 'book-add'});
  });

  testWidgets('a control without a name gives neither its key nor its text', (
    tester,
  ) async {
    final shelf = _Shelf();
    await shelf.show(tester);
    await shelf.record(values: false);
    await tester.tap(find.text('for Anna'));
    await tester.pumpAndSettle();
    expect(shelf.steps.map(_what), [('shelf.tap', 'other', shelfPage)]);
    expect(shelf.steps.single.payload.values, isEmpty);
  });

  testWidgets('a switch is a step with the state it was left in', (
    tester,
  ) async {
    final shelf = _Shelf();
    await shelf.show(tester);
    await shelf.record(values: true);
    await tester.tap(_at('book-lent'));
    await tester.pumpAndSettle();
    expect(shelf.steps.map(_what), [('shelf.tap', 'book-lent', shelfPage)]);
    expect(
      shelf.steps.single.values,
      StepValues.of({'checked': const FlagValue(on: true)}),
    );
  });

  testWidgets('a text is a step with its value only where values are kept', (
    tester,
  ) async {
    final shelf = _Shelf();
    await shelf.show(tester);
    await shelf.record(values: false);
    await _fill(tester, 'book-title', 'red paper');
    expect(shelf.steps.map(_what), [('shelf.fill', 'book-title', shelfPage)]);
    expect(shelf.steps.single.values, StepValues.none);

    await shelf.recorder.stop();
    await shelf.record(values: true);
    await _fill(tester, 'book-title', 'blue paper');
    expect(
      shelf.steps.single.values,
      StepValues.of({'value': TextValue('blue paper')}),
    );
  });

  testWidgets('a field left as it was found is no step, a cleared one is', (
    tester,
  ) async {
    /// Goes into the title and out of it again.
    Future<void> visit() async {
      await tester.showKeyboard(_at('book-title'));
      await tester.pump();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
    }

    final shelf = _Shelf();
    await shelf.show(tester);
    await shelf.record(values: true);
    await visit();
    await tester.showKeyboard(_at('book-title'));
    await tester.tap(_at('book-lent'));
    await tester.pumpAndSettle();
    expect(shelf.steps.map(_what), [('shelf.tap', 'book-lent', shelfPage)]);

    await _fill(tester, 'book-title', 'red paper');
    await visit();
    expect(shelf.steps, hasLength(2));
    await _fill(tester, 'book-title', '');
    expect(shelf.steps, hasLength(3));
    expect(shelf.steps.last.values, StepValues.of({'value': TextValue('')}));

    // What stood there before the recording was not typed in it either.
    await _fill(tester, 'book-title', 'blue paper');
    await shelf.recorder.stop();
    await shelf.record(values: true);
    await visit();
    expect(shelf.steps, isEmpty);
  });

  testWidgets('a field not on the list, or a private one, gives no value away',
      (tester) async {
    final shelf = _Shelf();
    await shelf.show(tester);
    await shelf.record(values: false);
    await _fill(tester, 'hall-7', 'Anna');
    expect(shelf.steps.map(_what), [('shelf.fill', 'other', shelfPage)]);
    expect(shelf.steps.single.values, StepValues.none);

    await shelf.recorder.stop();
    await shelf.record(values: true);
    await _fill(tester, 'mail', 'anna@example.org');
    expect(
      shelf.steps.single.values,
      StepValues.of({'value': const RedactedValue(16)}),
    );
  });

  testWidgets('a page and a window are steps', (tester) async {
    final shelf = _Shelf();
    await shelf.show(tester);
    await shelf.record(values: false);
    unawaited(shelf.navigator.open(bookPage, ask: false, atControl: false));
    await tester.pumpAndSettle();
    expect(shelf.steps.map(_what), [('shelf.open', bookPage, bookPage)]);
    expect(shelf.steps.single.payload.values, {'label': 'page.book'});

    unawaited(shelf.navigator.open(shelfPage, ask: false, atControl: false));
    await tester.pumpAndSettle();
    await tester.tap(_at('ask'));
    await tester.pumpAndSettle();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    // The window says what the tap led to; the tap itself gives way to it.
    expect(shelf.steps.map((s) => s.action).skip(2), [
      'shelf.window',
      'shelf.window_closed',
    ]);
  });

  testWidgets('a command is kept with its refusal, and the next with its '
      'success', (tester) async {
    final shelf = _Shelf();
    await shelf.show(tester);
    await shelf.record(values: false);
    await _fill(tester, 'book-title', 'red paper');
    await tester.enterText(_at('book-title'), 'blue paper');
    expect(shelf.capture.typedText.unsaved, isTrue);

    final refused = shelf.capture.commandStarted('save')!;
    shelf.capture.commandEnded(refused, 'shelf.refused');
    expect(shelf.capture.typedText.unsaved, isTrue);
    final saved = shelf.capture.commandStarted('save')!;
    shelf.capture.typedText.saved();
    shelf.capture.commandEnded(saved, 'shelf.kept');
    expect(shelf.capture.typedText.unsaved, isFalse);
    expect(
      [for (final s in shelf.steps.skip(1)) s.state],
      [
        ObservationState.attempted,
        ObservationState.refused,
        ObservationState.attempted,
        ObservationState.confirmed,
      ],
    );
  });

  testWidgets('a button that saves at once comes before its command, and the '
      'field that keeps the focus before the button', (tester) async {
    final shelf = _Shelf();
    await shelf.show(tester);
    await shelf.record(values: false);
    await tester.tap(_at('book-add'));
    await tester.enterText(_at('book-title'), 'Dune');
    await tester.tap(_at('book-save'));
    await tester.pumpAndSettle();
    // Left only now: the field still holds what was noted.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(shelf.steps.where((s) => s.op == null || s.isAttempt).map(_what), [
      ('shelf.tap', 'book-add', shelfPage),
      ('shelf.fill', 'book-title', shelfPage),
      ('shelf.tap', 'book-save', shelfPage),
      ('shelf.command', 'save', shelfPage),
    ]);
  });

  testWidgets('a text sent with the key of the keyboard comes before its '
      'command', (tester) async {
    final shelf = _Shelf();
    await shelf.show(tester);
    await shelf.record(values: true);
    await tester.enterText(_at('book-title'), 'Dune');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(shelf.steps.where((s) => s.op == null || s.isAttempt).map(_what), [
      ('shelf.fill', 'book-title', shelfPage),
      ('shelf.command', 'save', shelfPage),
    ]);
    expect(shelf.steps.first.values.entries['value'], TextValue('Dune'));
  });

  testWidgets('a field is one step for each text it held', (tester) async {
    final shelf = _Shelf();
    await shelf.show(tester);
    await shelf.record(values: true);
    await _fill(tester, 'book-title', 'Dune');
    await tester.tap(_at('book-add'));
    await _fill(tester, 'book-title', 'Dune');
    await _fill(tester, 'book-title', 'Emma');
    expect(shelf.steps.map(_what), [
      ('shelf.fill', 'book-title', shelfPage),
      ('shelf.tap', 'book-add', shelfPage),
      ('shelf.fill', 'book-title', shelfPage),
    ]);
  });

  testWidgets('who follows hears pointer and keyboard once, and nothing is '
      'recorded for them', (tester) async {
    final shelf = _Shelf()..listener = _HeardFollower();
    await shelf.show(tester);
    await tester.tap(_at('book-add'));
    await tester.pumpAndSettle();
    Focus.of(tester.element(find.text('Add a book'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.tap(_at('book-lent'));
    await tester.pumpAndSettle();
    expect(shelf.listener!.heard, [
      'shelf.tap book-add',
      'shelf.tap book-add',
      'shelf.tap book-lent',
    ]);

    final command = shelf.capture.commandStarted('save')!;
    shelf.capture.commandEnded(command, 'shelf.kept');
    expect(shelf.listener!.heard.skip(3), [
      'shelf.command save?',
      'shelf.command save shelf.kept',
    ]);
    expect(shelf.pressed, 2);
    expect(shelf.steps, isEmpty);
  });

  testWidgets('who follows hears the text and the button before the command', (
    tester,
  ) async {
    final shelf = _Shelf()..listener = _HeardFollower();
    await shelf.show(tester);
    await tester.enterText(_at('book-title'), 'Dune');
    await tester.tap(_at('book-save'));
    await tester.pumpAndSettle();
    await tester.enterText(_at('book-title'), 'Emma');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(shelf.listener!.heard, [
      'shelf.fill book-title',
      'shelf.tap book-save',
      'shelf.command save?',
      'shelf.command save shelf.refused',
      'shelf.fill book-title',
      'shelf.command save?',
      'shelf.command save shelf.kept',
    ]);
  });

  testWidgets('a protected page is not noted, the page after it is', (
    tester,
  ) async {
    final shelf = _Shelf()..private = true;
    await shelf.show(tester);
    await shelf.record(values: false);
    await tester.tap(_at('book-add'));
    await _fill(tester, 'book-title', 'red paper');
    expect(shelf.steps, isEmpty);
    shelf.private = false;
    await tester.tap(_at('book-add'));
    await tester.pumpAndSettle();
    expect(shelf.steps.map(_what), [('shelf.tap', 'book-add', shelfPage)]);
  });

  testWidgets('a follower that fails stops neither the button nor the '
      'recording', (tester) async {
    final shelf = _Shelf()..listener = (_HeardFollower()..broken = true);
    await shelf.show(tester);
    await shelf.record(values: false);
    await tester.tap(_at('book-add'));
    await tester.pumpAndSettle();
    expect(shelf.pressed, 1);
    expect(shelf.steps.map(_what), [('shelf.tap', 'book-add', shelfPage)]);
    expect(shelf.heard.messages, ['guide_not_told']);
  });

  testWidgets("the recorder's own control is never a step", (tester) async {
    final shelf = _Shelf();
    await shelf.show(tester);
    await shelf.record(values: false);
    await tester.pumpAndSettle();
    await tester.tap(_at('recording-indicator-task-recorder-recording'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(shelf.steps, isEmpty);
  });
}
