// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bar over the invented shop while a task is recorded: it says how it
// goes, pauses, goes on, opens the recorder and ends it.

import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:deskilo_task_recording/deskilo_task_recording.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'captured_shop.dart';

/// Words nobody would write, so a test sees where each of them is shown.
class _Words implements RecordingWords {
  const _Words();

  @override
  String get paused => 'w-paused';
  @override
  String get recording => 'w-recording';
  @override
  String recordingWith(int steps) => 'w-steps $steps';
  @override
  String get pause => 'w-pause';
  @override
  String get resume => 'w-resume';
  @override
  String get stop => 'w-stop';
  @override
  String get pageMissing => 'w-page-missing';
  @override
  String get close => 'w-close';
}

/// Does with the shop's recorder what the bar asks.
class _Commands implements RecordingCommands {
  _Commands(this._recorder);

  final RecorderController _recorder;

  /// How often the recorder's page was asked for.
  int opened = 0;

  @override
  void open() => opened++;
  @override
  void pause() => _recorder.pause();
  @override
  void resume() => _recorder.resume();
  @override
  Future<void> stop() => _recorder.stop();
}

/// Shows [shop] with the bar over it; the answer is what the bar asked.
Future<_Commands> _show(WidgetTester tester, CapturedShop shop) async {
  final commands = _Commands(shop.recorder);
  await shop.show(
    tester,
    over: Positioned.fill(
      child: StreamBuilder(
        stream: shop.recorder.changes,
        builder: (_, status) => RecordingBar(
          status: status.data,
          words: const _Words(),
          commands: commands,
        ),
      ),
    ),
  );
  return commands;
}

/// Taps the control with [key] and lets the shop come to rest.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

final _bar = find.byKey(const ValueKey('recording-indicator'));

void main() {
  testWidgets('the bar is there while a task is recorded, and counts', (
    tester,
  ) async {
    final shop = CapturedShop();
    final commands = await _show(tester, shop);
    expect(_bar, findsNothing);
    await shop.record();
    await tester.pumpAndSettle();
    expect(find.text('w-recording'), findsOneWidget);
    expect(find.bySemanticsLabel('w-steps 0'), findsOneWidget);
    await _tap(tester, 'pay');
    expect(find.bySemanticsLabel('w-steps 1'), findsOneWidget);

    await _tap(tester, 'recording-indicator-task-recorder-recording');
    expect(commands.opened, 1);
    expect(shop.steps, hasLength(1));
  });

  testWidgets('a pause leaves out what is done, and it goes on after it', (
    tester,
  ) async {
    final shop = CapturedShop();
    await _show(tester, shop);
    await shop.record();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('w-pause'), findsOneWidget);
    await _tap(tester, 'recording-indicator-pause');
    expect(shop.recorder.state, RecorderState.paused);
    expect(find.text('w-paused'), findsOneWidget);
    await _tap(tester, 'pay');
    expect(shop.steps, isEmpty);

    expect(find.bySemanticsLabel('w-resume'), findsOneWidget);
    await _tap(tester, 'recording-indicator-pause');
    expect(find.text('w-recording'), findsOneWidget);
    await _tap(tester, 'pay');
    expect(shop.steps.map((s) => s.target), ['pay']);
  });

  testWidgets('the bar ends the task and goes away', (tester) async {
    final shop = CapturedShop();
    await _show(tester, shop);
    await shop.record();
    await tester.pumpAndSettle();
    await _tap(tester, 'pay');
    await _tap(tester, 'recording-indicator-stop');
    expect(shop.recorder.state, RecorderState.ended);
    expect(shop.steps.map((s) => s.target), ['pay']);
    expect(_bar, findsNothing);
    expect(find.text('w-page-missing'), findsNothing);
  });

  testWidgets('a task that ended without a page says so until it is closed, '
      'and again the next time', (tester) async {
    final shop = CapturedShop(initialPage: null);
    await _show(tester, shop);
    for (var time = 0; time < 2; time++) {
      await shop.record();
      await tester.pumpAndSettle();
      await _tap(tester, 'gift');
      await _tap(tester, 'pay');
      expect(_bar, findsNothing);
      expect(find.text('w-page-missing'), findsOneWidget);
      await _tap(tester, 'recording-reference-error-close');
      expect(find.text('w-page-missing'), findsNothing);
    }
    expect(shop.paid, 2);
  });
}
