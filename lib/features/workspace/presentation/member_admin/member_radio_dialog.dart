// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #825 — the one-choice dialog a member's setting is picked in: each option a
// row with a radio mark on the current one, a help dot in the title, and an
// option the member cannot take shown but not offered.
import 'package:flutter/material.dart';

import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/open_modal.dart';

/// The dialog's words and help: its [title] and the [anchor] its dot opens.
typedef MemberChoiceTitle = ({String title, String anchor});

/// Asks for one of [options] (value, label), [current] marked; [offered]
/// false greys an option out. Null when dismissed. [keyOf] keys each row, a
/// literal pattern at the call so the task recorder names the row.
Future<T?> showMemberChoice<T extends Enum>(
  BuildContext context, {
  required MemberChoiceTitle title,
  required List<(T, String)> options,
  required T current,
  required Key Function(T value) keyOf,
  bool Function(T value)? offered,
}) {
  final l10n = context.l10n;
  return showAppDialog<T>(
    context: context,
    builder: (context) => SimpleDialog(
      title: HelpDotTitle(
        title.title,
        l10n.helpHintMembersTopic,
        anchor: title.anchor,
      ),
      children: [
        for (final (value, label) in options)
          SimpleDialogOption(
            key: keyOf(value),
            onPressed: offered?.call(value) ?? true
                ? () => Navigator.of(context).pop(value)
                : null,
            child: Row(
              children: [
                Icon(
                  current == value
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: Text(label)),
              ],
            ),
          ),
      ],
    ),
  );
}
