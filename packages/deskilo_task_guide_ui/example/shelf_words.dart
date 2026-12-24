// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every word of the shelf. The packages bring none: an app says them in the
// language of its reader.

import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:deskilo_task_recording/deskilo_task_recording.dart';
import 'package:flutter/widgets.dart';

/// The texts of the app itself.
abstract final class ShelfText {
  /// The texts of pages and controls, by the key a recording keeps in their
  /// place.
  static const byKey = {
    'page.shelf': 'My books',
    'page.book': 'New book',
    'book-add': 'Add a book',
    'book-title': 'Title',
    'book-lent': 'Lent to somebody',
    'book-save': 'Save',
  };

  /// Why a book was not kept.
  static const titleMissing = 'A book needs a title.';

  /// What to do after a refusal.
  static const afterRefusal = 'Enter a title, then press "Save" again.';

  /// The end of a guide.
  static const guideCompleted = 'You did every step.';

  /// Starts a recording.
  static const record = 'Record a task';

  /// Starts the guide of the last recording.
  static const follow = 'Show me how';

  /// The question before a recording.
  static const recordQuestion =
      'What you do is kept as a list of steps. Keep what you type and switch, '
      'too?';

  /// The recording holds neither a typed text nor a switch.
  static const withoutValues = 'Only the steps';

  /// The recording holds the typed text and the state of each switch.
  static const withValues = 'The steps and what I enter';

  /// The question before typed text is lost.
  static const leaveQuestion = 'Leave this page without saving?';

  /// The reader stays with what is typed.
  static const stay = 'Stay';

  /// The reader gives up what is typed.
  static const leave = 'Leave';
}

/// Serves [ControlWords]: finds the key of a text the app wrote itself, so
/// that a book's title is never taken for one.
class ShelfControlWords implements ControlWords {
  /// The one set of words.
  const ShelfControlWords();

  @override
  String? keyOf(String? text) => ShelfText.byKey.entries
      .where((entry) => entry.value == text)
      .firstOrNull
      ?.key;

  @override
  String? titleOf(Widget title) => title is Text ? title.data : null;
}

/// Serves [RecordingWords]: what the bar of a live recording says.
class ShelfRecordingWords implements RecordingWords {
  /// The one set of words.
  const ShelfRecordingWords();

  @override
  String get paused => 'Paused';
  @override
  String get recording => 'Recording';
  @override
  String recordingWith(int steps) => 'Recording, steps: $steps';
  @override
  String get pause => 'Pause the recording';
  @override
  String get resume => 'Go on recording';
  @override
  String get stop => 'Stop the recording';
  @override
  String get pageMissing => 'The recording ended on an unknown page.';
  @override
  String get close => 'Close';
}

/// Serves [GuideWords]: what the pane, the circle and its menu say.
class ShelfGuideWords implements GuideWords {
  /// The one set of words.
  const ShelfGuideWords();

  @override
  String get untitled => 'Add a book, step by step';
  @override
  String stepOf(int current, int total) => 'Step $current of $total';
  @override
  String restore(int current, int total) =>
      'Open the guide, step $current of $total';

  @override
  String step(GuideStep step) {
    final target = step.target;
    if (step.kind == GuideStepKind.instruction) {
      return step.text ?? ShelfText.afterRefusal;
    }
    return switch (step.action) {
      'shelf.open' when target != null => 'Go to "${page(target)}"',
      'shelf.tap' when target != null => 'Press "${ShelfText.byKey[target]}"',
      'shelf.fill' when target != null =>
        'Fill in "${ShelfText.byKey[target]}"',
      'shelf.command' => 'Save the book',
      _ => 'Do this step yourself',
    };
  }

  @override
  String page(String page) =>
      ShelfText.byKey[page == '/' ? 'page.shelf' : 'page.book']!;

  @override
  String status(GuideStepStatus status) => switch (status) {
    GuideStepStatus.pending => 'Open',
    GuideStepStatus.waiting => 'Waiting',
    GuideStepStatus.done => 'Done',
    GuideStepStatus.acknowledged => 'Read',
    GuideStepStatus.skipped => 'Left out',
    GuideStepStatus.passed => 'Not seen',
  };

  @override
  String get minimize => 'Make the guide small';
  @override
  String get close => 'Close the guide';
  @override
  String get stop => 'End the guide';
  @override
  String get resume => 'Go on';
  @override
  String get back => 'Back';
  @override
  String skip(GuideStep step) => 'Leave out';
  @override
  String get showMe => 'Show me';
  @override
  String get done => 'Done';
  @override
  String get allSteps => 'All steps';
  @override
  String get completed => ShelfText.guideCompleted;
  @override
  String goneThrough(int leftOut) => 'At the end. Steps left out: $leftOut';
  @override
  String get stopped => 'The guide was ended.';
  @override
  String get paused => 'The guide is paused.';
  @override
  String get blocked => 'Answer the open question first.';
  @override
  String get noDestination => 'This step has no page.';
  @override
  String get recovery => 'That did not work yet.';
  @override
  String get uncertain => 'Look whether the book is on the shelf already.';
  @override
  String get waiting => 'Waiting for the answer.';
  @override
  String openRecord(String page) => 'Open one from "${this.page(page)}".';
  @override
  String get severalControls => 'More than one control has this name.';
  @override
  String get notOnScreen => 'The control is not on the screen.';
}
