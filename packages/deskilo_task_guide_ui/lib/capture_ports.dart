// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the capture asks of its host: what the host calls each thing a person
// can do on any screen, its words, and who else wants to hear of it.
import 'package:flutter/widgets.dart';

/// The ids under which the host's registry lists what can be done on any
/// screen, whatever the screen.
class CaptureActions {
  /// The host's id for each of them.
  const CaptureActions({
    required this.openScreen,
    required this.tap,
    required this.commitField,
    required this.command,
    required this.openWindow,
    required this.closeWindow,
  });

  /// A page was opened.
  final String openScreen;

  /// A control was tapped.
  final String tap;

  /// A field was filled in and left.
  final String commitField;

  /// A command was given that no screen reports by itself.
  final String command;

  /// A dialog, a sheet or a menu was opened.
  final String openWindow;

  /// A dialog, a sheet or a menu was closed.
  final String closeWindow;
}

/// The host's own words, so that a step names a message and never the text
/// somebody typed or a record's name.
abstract interface class ControlWords {
  /// The key of the message that [text] is; null when it is none of the
  /// host's.
  String? keyOf(String? text);

  /// The name of the page whose bar shows [title]; null when it has none.
  String? titleOf(Widget title);
}

/// Who follows what a person does with the controls, recorded or not: a
/// running guide. It writes nothing down.
abstract interface class ControlFollower {
  /// The person did [action] to [target].
  void step(String action, {String? target});

  /// The person gave the command [target], which has not run yet. The answer
  /// takes its outcome; null when nobody waits for one.
  void Function(String outcome)? attempt(String action, {String? target});
}
