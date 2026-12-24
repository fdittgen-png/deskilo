// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a running guide shows, for any Flutter host: the layer over the app
// (GuideHost) with the pane, the circle it folds into with its menu, and the
// ring around a control. The host says how its controls are called
// (ControlNames), what the guide's words are (GuideWords) and where its pages
// are (GuideNavigator), and its session does what is asked (GuideCommands).
// And what a person does on any of its screens, captured for a recording and
// for a guide that is followed (ControlCapture), and the bar over them while a
// recording is live (RecordingBar).

export 'capture_ports.dart';
export 'control_capture.dart';
export 'control_names.dart';
export 'control_watch.dart';
export 'guide_attention.dart';
export 'guide_bubble.dart';
export 'guide_bubble_menu.dart';
export 'guide_commands.dart';
export 'guide_host.dart';
export 'guide_listener.dart';
export 'guide_menu_actions.dart';
export 'guide_navigator.dart';
export 'guide_pane.dart';
export 'guide_session_state.dart';
export 'guide_words.dart';
export 'recording_bar.dart';
export 'recording_ports.dart';
export 'src/guide_progress.dart' show guideStepNumber;
export 'toggle_capture.dart';
export 'typed_text.dart';
export 'ui_tree.dart';
export 'window_observer.dart';
