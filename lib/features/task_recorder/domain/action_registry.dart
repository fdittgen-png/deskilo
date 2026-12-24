// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the task recorder may say happened, and nothing else.
//
// A recorded step names a registered SURFACE, a registered ACTION on it and,
// for a command, a registered OUTCOME: stable names with a version, so a
// recording made today still reads the same after a screen is redesigned. A
// step is never a tap coordinate, a widget address, a button's words or an
// address with ids in it.
//
// The names belong to the features that report them; the app puts them
// together (app/recorder_actions.dart) and the recorder reads them here.

export 'package:deskilo_task_recording/action_catalogue.dart';
export '../../../app/recorder_actions.dart';
export 'registry_ui.dart' show uiUnkeyed;
export 'ui_vocabulary.g.dart';
