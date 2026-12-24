// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bar over the example app while a task is recorded: it says how it goes,
// pauses, goes on, tells the count and ends the recording.

import 'package:deskilo_task_recording/deskilo_task_recording.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../example/shelf.dart';
import '../example/shelf_app.dart';
import '../example/shelf_catalogue.dart';
import '../example/shelf_words.dart';

const _words = ShelfRecordingWords();

/// Shows a new shelf with the bar over it.
Future<Shelf> _show(WidgetTester tester) async {
  final shelf = Shelf();
  await tester.pumpWidget(ShelfApp(shelf: shelf));
  await tester.pumpAndSettle();
  return shelf;
}

/// Starts a recording of the steps alone.
Future<void> _record(WidgetTester tester, Shelf shelf) async {
  await shelf.record(values: false);
  await tester.pumpAndSettle();
}

/// Taps the control with [key] and lets the app come to rest.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

final _bar = find.byKey(const ValueKey('recording-indicator'));

void main() {
  testWidgets('the bar is there while a task is recorded, and counts', (
    tester,
  ) async {
    final shelf = await _show(tester);
    expect(_bar, findsNothing);
    await _record(tester, shelf);
    expect(find.text(_words.recording), findsOneWidget);
    expect(find.bySemanticsLabel(_words.recordingWith(0)), findsOneWidget);
    // The button and the page it opened.
    await _tap(tester, 'book-add');
    expect(find.bySemanticsLabel(_words.recordingWith(2)), findsOneWidget);

    await _tap(tester, 'recording-indicator-task-recorder-recording');
    expect(find.text(_words.recordingWith(2)), findsOneWidget);
    expect(shelf.recorder.status.stepCount, 2);
  });

  testWidgets('a pause leaves out what is done, and it goes on after it', (
    tester,
  ) async {
    final shelf = await _show(tester);
    await _record(tester, shelf);
    expect(find.bySemanticsLabel(_words.pause), findsOneWidget);
    await _tap(tester, 'recording-indicator-pause');
    expect(shelf.recorder.state, RecorderState.paused);
    expect(find.text(_words.paused), findsOneWidget);
    await _tap(tester, 'book-add');
    expect(shelf.recorder.status.stepCount, 0);

    expect(find.bySemanticsLabel(_words.resume), findsOneWidget);
    await _tap(tester, 'recording-indicator-pause');
    expect(find.text(_words.recording), findsOneWidget);
    await _tap(tester, 'book-save');
    // The page opened during the pause is known all the same.
    final first = shelf.recorder.snapshot!.steps.first;
    expect((first.target, first.page), ('book-save', bookPage));
  });

  testWidgets('the bar ends the task, goes away and a guide is offered', (
    tester,
  ) async {
    final shelf = await _show(tester);
    await _record(tester, shelf);
    await _tap(tester, 'book-add');
    expect(shelf.session.offered.value, isNull);
    await _tap(tester, 'recording-indicator-stop');
    expect(shelf.recorder.state, RecorderState.ended);
    expect(shelf.session.offered.value!.steps, hasLength(2));
    expect(_bar, findsNothing);
    expect(find.text(_words.pageMissing), findsNothing);
  });

  testWidgets('a task that ended without a page says so until it is closed, '
      'and again the next time', (tester) async {
    final shelf = await _show(tester);
    await _tap(tester, 'book-add');
    for (var time = 0; time < 2; time++) {
      await _record(tester, shelf);
      shelf.recorder.setPage(null);
      await _tap(tester, 'book-save');
      expect(_bar, findsNothing);
      expect(find.text(_words.pageMissing), findsOneWidget);
      await _tap(tester, 'recording-reference-error-close');
      expect(find.text(_words.pageMissing), findsNothing);
    }
  });
}
