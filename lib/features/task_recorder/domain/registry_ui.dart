// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2142 — the generic layer: what the recorder notes on ANY screen, the
// ones with no seam of their own included. A screen's own seam stays the
// precise layer and wins where both would speak.
//
//   * a screen opened, named by its route PATTERN (never an id or query)
//     and, when it is one of the app's own words, its title;
//   * a tap, named by the control's string key (a literal of the source,
//     or its pattern with the dynamic parts as `{}`) and, when it is one
//     of the app's own words, its label — stored as the message key and
//     shown back in the reader's language;
//   * a field left, named the same way, never its value;
//   * a guarded command, named by its runGuarded message, attempt first
//     and its real result after;
//   * a window (dialog, sheet) opened and closed.
//
// The names come from ui_vocabulary.g.dart (tool/recorder_vocabulary.dart).
// Anything outside it is a visible gap ("an unnamed control"), never raw
// text; and an older reader drops a name it does not know rather than
// refusing the file (soft targets and values).

import 'package:deskilo_task_recording/action_catalogue.dart';

import 'safe_payload.dart' show meTabField;
import 'ui_vocabulary.g.dart';

/// The surfaces that are no feature's own.
abstract final class ScreenSurfaces {
  static const anyNavigation = 'navigation.any';
  static const recorderControls = 'recorder.controls';
  static const any = 'ui.any';
}

/// What a person does on any screen, and with the recorder itself.
abstract final class ScreenActions {
  static const recorderControl = 'recorder.control';
  static const openScreen = 'ui.open_screen';
  static const tap = 'ui.tap';
  static const commitField = 'ui.commit_field';
  static const command = 'ui.command';
  static const openWindow = 'ui.open_window';
  static const closeWindow = 'ui.close_window';
}

/// How a guarded command can end.
abstract final class ScreenOutcomes {
  static const commandDone = 'command.done';
  static const commandPending = 'command.pending';
  static const commandRefused = 'command.refused';
  static const commandUnknown = 'command.unknown';
}

/// A tapped control with no listed key.
const String uiUnkeyed = 'unkeyed';

/// The control a tap or a filled field names: the target is its key.
String? _controlNamedByTarget(String target) => target;

/// The surfaces, for the app's list of all.
const List<RecorderSurface> uiSurfaces = [
  RecorderSurface(ScreenSurfaces.recorderControls, recorderControl: true),
  RecorderSurface(ScreenSurfaces.any),
  RecorderSurface(ScreenSurfaces.anyNavigation),
];

/// What each action may say of itself and how it can end.
const List<ActionSpec> uiActionSpecs = [
  ActionSpec(
    ScreenActions.openScreen,
    surface: ScreenSurfaces.any,
    generic: GenericAction.openScreen,
    kind: ActionKind.navigate,
    targets: uiRoutes,
    payloadFields: {'label', meTabField},
    softTargets: true,
  ),
  ActionSpec(
    ScreenActions.tap,
    surface: ScreenSurfaces.any,
    generic: GenericAction.tap,
    kind: ActionKind.select,
    controlOf: _controlNamedByTarget,
    targets: {...uiKeys, ...uiKeyPatterns, uiUnkeyed},
    payloadFields: {'label'},
    softTargets: true,
  ),
  ActionSpec(
    ScreenActions.commitField,
    surface: ScreenSurfaces.any,
    generic: GenericAction.commitField,
    kind: ActionKind.fieldCommit,
    controlOf: _controlNamedByTarget,
    targets: {...uiKeys, ...uiKeyPatterns, uiUnkeyed},
    payloadFields: {'label'},
    softTargets: true,
  ),
  ActionSpec(
    ScreenActions.command,
    surface: ScreenSurfaces.any,
    generic: GenericAction.command,
    kind: ActionKind.submit,
    targets: uiCommandMessages,
    softTargets: true,
    outcomes: {
      ScreenOutcomes.commandDone,
      ScreenOutcomes.commandPending,
      ScreenOutcomes.commandRefused,
      ScreenOutcomes.commandUnknown,
    },
  ),
  ActionSpec(
    ScreenActions.openWindow,
    surface: ScreenSurfaces.any,
    generic: GenericAction.openWindow,
    kind: ActionKind.open,
  ),
  ActionSpec(
    ScreenActions.closeWindow,
    surface: ScreenSurfaces.any,
    generic: GenericAction.closeWindow,
    kind: ActionKind.cancel,
  ),
];

/// What each result means.
const List<OutcomeSpec> uiOutcomeSpecs = [
  OutcomeSpec(ScreenOutcomes.commandDone, state: ObservationState.confirmed),
  OutcomeSpec(ScreenOutcomes.commandPending, state: ObservationState.pending),
  OutcomeSpec(
    ScreenOutcomes.commandRefused,
    state: ObservationState.refused,
    payloadFields: {'refusal'},
  ),
  OutcomeSpec(
    ScreenOutcomes.commandUnknown,
    state: ObservationState.outcomeUnknown,
  ),
];
