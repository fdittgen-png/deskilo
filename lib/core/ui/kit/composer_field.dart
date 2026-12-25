// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 10 -- the field a message is written in: it grows from one line,
// Return is a new line, Ctrl/Cmd+Enter sends (ComposerSendKeys). Not a form
// field: what it holds is sent, not saved.
import 'package:flutter/material.dart';

import '../composer_send_keys.dart';

/// A message composer's field over [controller]: [label] while empty, up to [maxLines] lines and [maxLength]
/// characters. [onSend], when given, is what Ctrl/Cmd+Enter does (the composer's Send button runs the same).
/// [counter] replaces the platform's count: null keeps it, empty hides it.
class AppComposerField extends StatelessWidget {
  const AppComposerField({
    super.key,
    required this.controller,
    required this.label,
    this.onSend,
    this.maxLength,
    this.maxLines = 5,
    this.enabled = true,
    this.autofocus = false,
    this.onChanged,
    this.counter,
  });

  final TextEditingController controller;
  final String label;
  final VoidCallback? onSend;
  final int? maxLength;
  final int maxLines;
  final bool enabled, autofocus;
  final ValueChanged<String>? onChanged;
  final String? counter;

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      controller: controller,
      enabled: enabled,
      autofocus: autofocus,
      minLines: 1,
      maxLines: maxLines,
      maxLength: maxLength,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        // a line to write in, not a form: its name gives way to the words
        floatingLabelBehavior: FloatingLabelBehavior.never,
        counterText: counter,
      ),
    );
    final send = onSend;
    return send == null ? field : ComposerSendKeys(controller: controller, onSend: send, child: field);
  }
}
