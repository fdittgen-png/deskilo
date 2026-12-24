// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:deskilo_task_recording/guide_run.dart';
import 'package:deskilo_task_recording/task_guide.dart';

/// Every sentence the guide's widgets show or read out. The host answers in the
/// language of its reader; the package holds no sentence itself.
abstract class GuideWords {
  /// For a host's own words.
  const GuideWords();

  /// The heading of a guide whose author gave it no title.
  String get untitled;

  /// Which step of how many the reader is at.
  String stepOf(int current, int total);

  /// What the circle does, and how far the guide is.
  String restore(int current, int total);

  /// What [step] asks the reader to do.
  String step(GuideStep step);

  /// The name of [page], as a guide's file names it.
  String page(String page);

  /// How far a step got, for the list of all steps.
  String status(GuideStepStatus status);

  // The buttons.

  /// Folds the pane into the circle.
  String get minimize;

  /// Puts an ended guide away.
  String get close;

  /// Ends the guide before its last step.
  String get stop;

  /// Goes on after a pause.
  String get resume;

  /// Goes to the step before.
  String get back;

  /// Leaves [step] undone and goes on.
  String skip(GuideStep step);

  /// Points at the control of the step.
  String get showMe;

  /// Says that a step nobody can check is done.
  String get done;

  /// Opens and closes the list of all steps.
  String get allSteps;

  // The notices.

  /// Every step was done.
  String get completed;

  /// The guide was gone through, but [leftOut] steps were not done.
  String goneThrough(int leftOut);

  /// The reader stopped the guide.
  String get stopped;

  /// Why the guide waits now, and where it goes on.
  String get paused;

  /// Something else on the screen has to be answered first.
  String get blocked;

  /// No page is known for a step.
  String get noDestination;

  /// The step is advice after a refusal.
  String get recovery;

  /// Nobody knows whether the command before the pause was done.
  String get uncertain;

  /// The answer to the command has not come yet.
  String get waiting;

  /// The reader has to open the record that [page] shows.
  String openRecord(String page);

  /// More than one control on the page has the name of the step's.
  String get severalControls;

  /// The control of the step is not on the screen.
  String get notOnScreen;
}
