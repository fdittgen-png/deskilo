// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The names of this app's controls, handed to the guide's package in one place: the keys and the patterns of the
// generated vocabulary, and the one name of every key that is not in it -- never a value typed into it. And which
// keys are the recorder's own controls, never noted. No widget.
import 'package:deskilo_task_guide_ui/control_names.dart';

import '../../domain/registry_ui.dart' show uiUnkeyed;
import '../../domain/ui_vocabulary.g.dart' show uiKeyPatterns, uiKeys;

/// What the controls of this app are called in a recording and in a guide.
final ControlNames uiControlNames = ControlNames(exact: uiKeys, patterns: uiKeyPatterns, unnamed: uiUnkeyed);

/// A key as the recorder may name it: listed, its pattern, or a gap.
String nameOfUiKey(String? key) => uiControlNames.nameOf(key);

/// The recorder's own controls (its indicator, its workbench, a guide's card): never noted.
bool isRecorderControlKey(String? key) =>
    key != null &&
    (key.startsWith('recording-indicator') ||
        key.startsWith('task-recorder') ||
        key.startsWith('task-recording') ||
        key.startsWith('task-workbench') ||
        key.startsWith('guide-'));
