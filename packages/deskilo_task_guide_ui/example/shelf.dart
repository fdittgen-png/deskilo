// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The shelf behind its pages: the books, and everything the two packages are
// given. Who writes such an app begins here.

import 'dart:async';

import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:deskilo_task_recording/deskilo_task_recording.dart';
import 'package:flutter/material.dart';

import 'shelf_catalogue.dart';
import 'shelf_navigator.dart';
import 'shelf_session.dart';
import 'shelf_words.dart';

export 'shelf_words.dart' show ShelfText;

/// One book on the shelf.
@immutable
class Book {
  /// A book called [title].
  const Book(this.title, {required this.lent});

  /// What it is called.
  final String title;

  /// Whether somebody else has it now.
  final bool lent;

  @override
  bool operator ==(Object other) =>
      other is Book && other.title == title && other.lent == lent;

  @override
  int get hashCode => Object.hash(title, lent);
}

/// Serves [RecordingCommands] and holds the other ports together: one object
/// for the life of the app.
class Shelf implements RecordingCommands {
  /// An empty shelf; what goes wrong beside the task is noted in [log].
  Shelf({this.log = const SilentTaskLog()});

  /// Serves [TaskLog]; the silent one keeps nothing.
  final TaskLog log;

  /// The books, the newest last.
  final ValueNotifier<List<Book>> books = ValueNotifier(const []);

  /// The guide that is followed.
  final ShelfSession session = ShelfSession();

  /// Where the recordings are kept.
  final MemoryRecordings recordings = MemoryRecordings();

  /// Shows a line at the foot of the app.
  final GlobalKey<ScaffoldMessengerState> messenger = GlobalKey();

  /// Turns what a person does into the steps of a recording.
  late final RecorderController recorder = RecorderController(
    sink: recordings,
    platform: RecordingPlatform.unknown,
    registry: shelfRegistry,
    pages: const ShelfPages(),
    log: log,
    initialPage: shelfPage,
  );

  /// Knows and opens the pages; the recorder hears of a page before its steps.
  late final ShelfNavigator navigator = ShelfNavigator(
    typed: () => capture.typedText.unsaved,
    onOpened: (page) {
      recorder.setPage(page);
      capture.screenOpened(page);
    },
  );

  /// Sees what a person does on every page, for the recorder and the guide.
  late final ControlCapture capture = ControlCapture(
    controller: () => recorder,
    follower: () => follower,
    protectedNow: () => protectedNow,
    actions: shelfActions,
    names: shelfNames,
    words: const ShelfControlWords(),
    log: log,
  );

  /// Who hears of each step now: the guide while one is followed.
  ControlFollower? get follower => session.state.value.active ? session : null;

  /// Whether the page on top is private. The shelf has none; an app says true
  /// on a page to sign in or to pay.
  bool get protectedNow => false;

  /// Keeps [book], or refuses it when it has no title. The capture hears of the
  /// command before it runs and of its result after it.
  Future<bool> save(Book book) async {
    // The tap on the button is noted when its handlers are done. A command that
    // begins earlier takes its place, and the guide could not point at it.
    await Future<void>.value();
    final command = capture.commandStarted('save');
    final accepted = book.title.isNotEmpty;
    if (accepted) {
      books.value = [...books.value, book];
      capture.typedText.saved();
    }
    if (command != null) {
      capture.commandEnded(command, accepted ? 'shelf.kept' : 'shelf.refused');
    }
    return accepted;
  }

  /// Starts a recording, with what is typed and switched only where [values]
  /// says so.
  Future<bool> record({required bool values}) => recorder.start(
    scope: const RecorderScope('shelf'),
    captureValues: values,
  );

  @override
  void open() => messenger.currentState?.showSnackBar(
    SnackBar(
      content: Text(
        const ShelfRecordingWords().recordingWith(recorder.status.stepCount),
      ),
    ),
  );

  @override
  void pause() => recorder.pause();

  @override
  void resume() => recorder.resume();

  /// Ends the recording and offers its guide.
  @override
  Future<void> stop() async {
    final recording = await recorder.stop();
    if (recording == null || recording.steps.isEmpty) return;
    session.offered.value = compileGuide(
      recording,
      registry: shelfRegistry,
      pages: const ShelfPages(),
    );
  }
}
