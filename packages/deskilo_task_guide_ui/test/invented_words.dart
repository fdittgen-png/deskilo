// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:deskilo_task_recording/deskilo_task_recording.dart';

/// Words nobody would write, so a test sees where each of them is shown.
class InventedWords extends GuideWords {
  /// The one set of invented words.
  const InventedWords();

  @override
  String get untitled => 'w-untitled';
  @override
  String stepOf(int current, int total) => 'w-step $current/$total';
  @override
  String restore(int current, int total) => 'w-restore $current/$total';
  @override
  String step(GuideStep step) => 'w-do ${step.id}';
  @override
  String page(String page) => 'w-page $page';
  @override
  String status(GuideStepStatus status) => 'w-${status.name}';
  @override
  String get minimize => 'w-minimize';
  @override
  String get close => 'w-close';
  @override
  String get stop => 'w-stop';
  @override
  String get resume => 'w-resume';
  @override
  String get back => 'w-back';
  @override
  String skip(GuideStep step) => 'w-skip ${step.id}';
  @override
  String get showMe => 'w-show-me';
  @override
  String get done => 'w-done';
  @override
  String get allSteps => 'w-all-steps';
  @override
  String get completed => 'w-completed';
  @override
  String goneThrough(int leftOut) => 'w-left-out $leftOut';
  @override
  String get stopped => 'w-stopped';
  @override
  String get paused => 'w-paused';
  @override
  String get blocked => 'w-blocked';
  @override
  String get noDestination => 'w-no-destination';
  @override
  String get recovery => 'w-recovery';
  @override
  String get uncertain => 'w-uncertain';
  @override
  String get waiting => 'w-waiting';
  @override
  String openRecord(String page) => 'w-open-record $page';
  @override
  String get severalControls => 'w-several';
  @override
  String get notOnScreen => 'w-not-on-screen';
}
