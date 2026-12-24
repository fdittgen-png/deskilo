// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the capture makes of what a person does in an invented shop: steps with
// the names of the controls, and never a word somebody typed as a name.

import 'package:deskilo_task_recording/deskilo_task_recording.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'captured_shop.dart';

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
    final shop = CapturedShop();
    await shop.show(tester);
    await shop.record();
    await tester.tap(_at('pay'));
    await tester.pumpAndSettle();
    expect(shop.paid, 1);
    expect(shop.steps.map(_what), [('any.tap', 'pay', '/store')]);
    expect(shop.steps.single.payload.values, {'label': 'w.pay'});
  });

  testWidgets('a control without a name gives neither its key nor its text', (
    tester,
  ) async {
    final shop = CapturedShop();
    await shop.show(tester);
    await shop.record();
    await tester.tap(find.text('for Anna'));
    await tester.pumpAndSettle();
    expect(shop.steps.map(_what), [('any.tap', 'no-name', '/store')]);
    expect(shop.steps.single.payload.values, isEmpty);
  });

  testWidgets('a switch is a step with the state it was left in', (
    tester,
  ) async {
    final shop = CapturedShop();
    await shop.show(tester);
    await shop.record(values: true);
    await tester.tap(_at('gift'));
    await tester.pumpAndSettle();
    expect(shop.steps.map(_what), [('any.tap', 'gift', '/store')]);
    expect(
      shop.steps.single.values,
      StepValues.of({'checked': const FlagValue(on: true)}),
    );
  });

  testWidgets('a text is a step with its value only where values are kept', (
    tester,
  ) async {
    final shop = CapturedShop();
    await shop.show(tester);
    await shop.record();
    await _fill(tester, 'note', 'red paper');
    expect(shop.steps.map(_what), [('any.fill', 'note', '/store')]);
    expect(shop.steps.single.values, StepValues.none);

    await shop.recorder.stop();
    await shop.record(values: true);
    await _fill(tester, 'note', 'blue paper');
    expect(
      shop.steps.single.values,
      StepValues.of({'value': TextValue('blue paper')}),
    );
  });

  testWidgets('a field not on the list, or a private one, gives no value away',
      (tester) async {
    final shop = CapturedShop();
    await shop.show(tester);
    await shop.record();
    await _fill(tester, 'hall-7', 'Anna');
    expect(shop.steps.map(_what), [('any.fill', 'no-name', '/store')]);
    expect(shop.steps.single.values, StepValues.none);

    await shop.recorder.stop();
    await shop.record(values: true);
    await _fill(tester, 'mail', 'anna@example.org');
    expect(
      shop.steps.single.values,
      StepValues.of({'value': const RedactedValue(16)}),
    );
  });

  testWidgets('a page and a window are steps', (tester) async {
    final shop = CapturedShop();
    await shop.show(tester);
    await shop.record();
    shop.openShed();
    await tester.pumpAndSettle();
    expect(shop.steps.map(_what), [('any.open', '/shed', '/shed')]);
    expect(shop.steps.single.payload.values, {'label': 'w.shed'});

    shop.page.value = '/store';
    await tester.pumpAndSettle();
    await tester.tap(_at('ask'));
    await tester.pumpAndSettle();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    // The window says what the tap led to; the tap itself gives way to it.
    expect(shop.steps.map((s) => s.action).skip(1), [
      'any.window',
      'any.window-closed',
    ]);
  });

  testWidgets('a command is kept with its refusal, and the next with its '
      'success', (tester) async {
    final shop = CapturedShop();
    await shop.show(tester);
    await shop.record();
    await _fill(tester, 'note', 'red paper');
    await tester.enterText(_at('note'), 'blue paper');
    expect(shop.capture.typedText.unsaved, isTrue);

    final refused = shop.capture.commandStarted('save')!;
    shop.capture.commandEnded(refused, 'refused');
    expect(shop.capture.typedText.unsaved, isTrue);
    final saved = shop.capture.commandStarted('save')!;
    shop.capture.typedText.saved();
    shop.capture.commandEnded(saved, 'done');
    expect(shop.capture.typedText.unsaved, isFalse);
    expect(
      [for (final s in shop.steps.skip(1)) s.state],
      [
        ObservationState.attempted,
        ObservationState.refused,
        ObservationState.attempted,
        ObservationState.confirmed,
      ],
    );
  });

  testWidgets('who follows hears pointer and keyboard once, and nothing is '
      'recorded for them', (tester) async {
    final shop = CapturedShop()..follower = HeardFollower();
    await shop.show(tester);
    await tester.tap(_at('pay'));
    await tester.pumpAndSettle();
    Focus.of(tester.element(find.text('Pay'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.tap(_at('gift'));
    await tester.pumpAndSettle();
    expect(shop.follower!.heard, [
      'any.tap pay',
      'any.tap pay',
      'any.tap gift',
    ]);

    final command = shop.capture.commandStarted('save')!;
    shop.capture.commandEnded(command, 'done');
    expect(shop.follower!.heard.skip(3), [
      'any.command save?',
      'any.command save done',
    ]);
    expect(shop.paid, 2);
    expect(shop.steps, isEmpty);
  });

  testWidgets('a protected page is not noted, the page after it is', (
    tester,
  ) async {
    final shop = CapturedShop()..protected = true;
    await shop.show(tester);
    await shop.record();
    await tester.tap(_at('pay'));
    await _fill(tester, 'note', 'red paper');
    expect(shop.steps, isEmpty);
    shop.protected = false;
    await tester.tap(_at('pay'));
    await tester.pumpAndSettle();
    expect(shop.steps.map(_what), [('any.tap', 'pay', '/store')]);
  });

  testWidgets('a follower that fails stops neither the button nor the '
      'recording', (tester) async {
    final shop = CapturedShop()..follower = (HeardFollower()..broken = true);
    await shop.show(tester);
    await shop.record();
    await tester.tap(_at('pay'));
    await tester.pumpAndSettle();
    expect(shop.paid, 1);
    expect(shop.steps.map(_what), [('any.tap', 'pay', '/store')]);
    expect(shop.log.messages, ['guide_not_told']);
  });

  testWidgets("the recorder's own control is never a step", (tester) async {
    final shop = CapturedShop();
    await shop.show(
      tester,
      over: Align(
        alignment: Alignment.bottomRight,
        child: Material(
          child: InkWell(
            key: const ValueKey('recording-indicator-stop'),
            onTap: () => shop.paid++,
            child: const SizedBox.square(dimension: 48),
          ),
        ),
      ),
    );
    await shop.record();
    await tester.tap(_at('recording-indicator-stop'));
    await tester.pumpAndSettle();
    expect(shop.paid, 1);
    expect(shop.steps, isEmpty);
  });
}
