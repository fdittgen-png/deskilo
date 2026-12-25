// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands behind a row of settings: a choice, or a few fields that are saved together. On a business's page it is a
// dialog in the middle. In Me it opens where everything opens there, in the panel at the side at the desk and from below on
// a phone, with the same words, the same button and the same keys (docs/design/ME_DESIGN_LANGUAGE.md, The panel).
import 'package:flutter/material.dart';

import '../l10n/context_l10n.dart';
import '../theme/app_spacing.dart';
import 'adaptive/task_surface.dart';
import 'me_kit/me_peek.dart';
import 'me_kit/me_tokens.dart';
import 'open_modal.dart';

/// Opens the [SettingsDialog] [builder] makes. In Me it is a task: what was typed in it is asked about before it is lost.
Future<T?> showSettingsDialog<T>(BuildContext context, {required WidgetBuilder builder}) =>
    Theme.of(context).extension<MeTokens>() == null
    ? showAppDialog<T>(context: context, builder: builder)
    : showTask<T>(context, size: TaskSize.standard, builder: builder);

/// The frame of a choice or of a few fields, as the place it opens over has it.
class SettingsDialog extends StatelessWidget {
  /// A choice, taken with a tap.
  const SettingsDialog.choice({super.key, required this.title, this.about, required this.child})
    : save = null,
      cancelKey = null,
      busy = false;

  /// Fields that are saved together, with [save].
  const SettingsDialog.fields({
    super.key,
    required this.title,
    required this.child,
    required Widget this.save,
    required Key this.cancelKey,
    this.busy = false,
  }) : about = null;

  final String title;

  /// What there is to know before the choice.
  final Widget? about;
  final Widget child;
  final Widget? save;

  /// The key of the way out that saves nothing.
  final Key? cancelKey;

  /// Whether it is being saved.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final save = this.save, about = this.about;
    if (Theme.of(context).extension<MeTokens>() != null) {
      return MeSheet(
        title: title,
        about: about,
        closeKey: cancelKey,
        button: save,
        child: SingleChildScrollView(
          padding: save == null
              ? const EdgeInsets.only(bottom: MeSpace.s4)
              : const EdgeInsets.symmetric(horizontal: MeSpace.s4, vertical: MeSpace.s2),
          child: child,
        ),
      );
    }
    if (save == null) {
      return SimpleDialog(
        title: Text(title),
        children: [if (about != null) Padding(padding: AppSpacing.xlH, child: about), child],
      );
    }
    return AlertDialog(
      scrollable: true,
      title: Text(title),
      content: child,
      actions: [
        TextButton(
          key: cancelKey,
          onPressed: busy ? null : () => Navigator.of(context).pop(),
          child: Text(context.l10n.commonCancel),
        ),
        save,
      ],
    );
  }
}
