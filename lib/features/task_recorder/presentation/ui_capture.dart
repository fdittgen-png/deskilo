// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The capture of this app: what a person does on any screen, noted while a
// recording is live or a guide is followed. How it is read off the screen is
// in the package deskilo_task_guide_ui (ControlCapture); here it is told what
// this app calls things, and it hears of commands and windows through the
// app's one observer.
import 'package:deskilo_task_guide_ui/capture_ports.dart';
import 'package:deskilo_task_guide_ui/control_capture.dart';
import 'package:deskilo_task_guide_ui/window_observer.dart';

import '../../../core/observe/command_outcome.dart';
import '../../../core/observe/task_observer.dart';
import '../application/app_recorder.dart';
import '../domain/action_registry.dart';
import '../domain/safe_payload.dart' show meTabField;
import 'ui_capture/app_control_words.dart';
import 'ui_capture/ui_key_names.dart';

/// The live capture, while the recorder's indicator is mounted.
class UiCapture with TaskListener {
  /// A capture for the recorder [controller] answers with, silent while
  /// [protectedNow].
  UiCapture({
    required RecorderController Function() controller,
    required bool Function() protectedNow,
  }) {
    controls = ControlCapture(
      controller: controller,
      follower: _followerNow,
      protectedNow: protectedNow,
      actions: _actions,
      names: uiControlNames,
      words: words,
      log: const RecorderTaskLog(),
    );
  }

  /// What the app's registry calls each thing a person can do anywhere.
  static const _actions = CaptureActions(
    openScreen: RecorderActions.uiOpenScreen,
    tap: RecorderActions.uiTap,
    commitField: RecorderActions.uiCommitField,
    command: RecorderActions.uiCommand,
    openWindow: RecorderActions.uiOpenWindow,
    closeWindow: RecorderActions.uiCloseWindow,
  );

  /// The app's words in the language of the person.
  final AppControlWords words = AppControlWords();

  /// What reads the controls, and is told of each pointer.
  late final ControlCapture controls;

  /// Ends the listening that [attach] began.
  void Function()? _stopListening;

  /// A key as the recorder may name it: listed, its pattern, or a gap.
  static String nameOfKey(String? key) => nameOfUiKey(key);

  /// Who follows each control and page now, as the capture tells them.
  static ControlFollower? _followerNow() {
    final followers = taskObserver.followers;
    return followers == null ? null : _ObservedFollower(followers);
  }

  /// Starts noting.
  void attach() {
    _stopListening = taskObserver.listen(this);
    controls.attach();
  }

  /// Stops noting.
  void detach() {
    _stopListening?.call();
    _stopListening = null;
    controls.detach();
  }

  /// A screen was opened: its route [pattern], and which tab of Me it is.
  void screenOpened(String pattern, {String? meTab}) => controls.screenOpened(
    pattern,
    page: pattern == '/me' && meTab != null ? '/me?tab=$meTab' : null,
    payload: {meTabField: ?meTab},
  );

  @override
  bool get holdsUnsavedText => controls.typedText.unsaved;

  @override
  void windowChanged({required bool opened}) =>
      controls.windowChanged(opened: opened);

  @override
  Object? started(String domain, String message) => controls.commandStarted(
    uiCommandMessages.contains(message) ? message : null,
  );

  @override
  void ended(Object token, {Object? error, bool pending = false}) {
    if (error == null) controls.typedText.saved();
    final Observation came;
    if (pending) {
      came = (outcome: RecorderOutcomes.commandPending, payload: const {});
    } else if (error != null) {
      came = errorObservation(
        error,
        refused: RecorderOutcomes.commandRefused,
        unknown: RecorderOutcomes.commandUnknown,
      );
    } else {
      came = (outcome: RecorderOutcomes.commandDone, payload: const {});
    }
    controls.commandEnded(token, came.outcome, payload: came.payload);
  }
}

/// Passes what the capture tells on to those who follow through the app's
/// observer.
class _ObservedFollower implements ControlFollower {
  /// Speaks to [_audience], who followed when the control was used.
  const _ObservedFollower(this._audience);

  final TaskAudience _audience;

  @override
  void step(String action, {String? target}) =>
      _audience.step(action, target: target);

  @override
  void Function(String outcome)? attempt(String action, {String? target}) =>
      _audience.attempt(action, target: target)?.resolve;
}

/// Reports the windows of the navigator it watches to whoever listens; does
/// nothing while nobody does.
class RecorderWindowObserver extends WindowObserver {
  /// The observer of the app's navigator.
  RecorderWindowObserver() : super(taskObserver.windowChanged);
}
