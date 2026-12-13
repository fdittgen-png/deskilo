// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';

/// Ask for one line of text — the editor's "name this room" dialog.
///
/// Returns the trimmed answer, or null when dismissed or cancelled; the
/// caller decides whether an empty answer means anything.
///
/// Extracted from `level_canvas_screen.dart` (#1235), which had grown
/// past its length budget: a dialog that names a thing is not part of
/// what a canvas screen does.
Future<String?> showTextPrompt(
  BuildContext context, {
  required String title,
  required String label,
  String initial = '',
}) {
  final l10n = context.l10n;
  final controller = TextEditingController(text: initial);
  return showAppDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: AppTextField(
        controller: controller,
        label: label,
        autofocus: true,
      ),
      actions: [
        TextButton(
          key: const ValueKey('text-prompt-dialog-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('text-prompt-dialog-save'),
          onPressed: () => Navigator.of(context).pop(controller.text.trim()),
          child: Text(l10n.commonSave),
        ),
      ],
    ),
  );
}
