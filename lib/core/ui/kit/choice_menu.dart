// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 7 — a short choice without fields (a picker, a switch, a
// menu of what to do next), declared once and drawn where the window
// wants it: a menu anchored under its control at the desk, a bottom sheet
// on a phone. One tap chooses, so the desk gets no scrim and no close
// button (1.3 / 2.G: a short choice is a menu anchored to its control;
// `showTask` is for tasks). Escape closes the menu and the focus goes back
// to the control. Every choice keeps its own key in both, so a test and
// the recorder press what a person presses at any width.
import 'package:flutter/material.dart';

import '../adaptive/window_class.dart';
import '../app_sheet.dart';
import '../open_modal.dart';

/// One line of a [showChoiceMenu].
@immutable
class MenuChoice<T> {
  const MenuChoice({
    required this.key,
    required this.label,
    this.value,
    this.subtitle,
    this.leading,
    this.checked = false,
    this.dividerBefore = false,
    this.onChosen,
  });

  /// The line's own key, the same in the menu and in the sheet.
  final ValueKey<String> key;
  final String label;

  /// What choosing the line answers; null answers nothing (a line that
  /// only acts, through [onChosen]).
  final T? value;
  final String? subtitle;
  final Widget? leading;

  /// The current choice: marked with a check and announced as selected.
  final bool checked;

  /// A rule above the line: it starts another group (the way back after
  /// the choices).
  final bool dividerBefore;

  /// Run once the menu or the sheet has closed on this line.
  final VoidCallback? onChosen;
}

/// Shows [choices] as a menu under [anchor] (the control that asked, the
/// [context] itself when null) at the desk, or as a bottom sheet keyed
/// [sheetKey] on a phone. Answers the chosen line's value, after running
/// its [MenuChoice.onChosen]; null when nothing was chosen.
Future<T?> showChoiceMenu<T>(
  BuildContext context,
  List<MenuChoice<T>> choices, {
  BuildContext? anchor,
  Key? sheetKey,
}) async {
  final box = (anchor ?? context).findRenderObject();
  final overlay = Navigator.of(context).overlay?.context.findRenderObject();
  final MenuChoice<T>? chosen;
  if (WindowClass.of(context) == WindowClass.compact ||
      box is! RenderBox ||
      overlay is! RenderBox) {
    chosen = await showAppSheet<MenuChoice<T>>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => _ChoiceSheet<T>(key: sheetKey, choices: choices),
    );
  } else {
    // Under the control, as wide as the menu needs: a zero-high rect at
    // the control's bottom edge.
    final origin = box.localToGlobal(Offset.zero, ancestor: overlay);
    final under = Rect.fromLTWH(
      origin.dx,
      origin.dy + box.size.height,
      box.size.width,
      0,
    );
    chosen = await openModal<MenuChoice<T>>(
      context,
      kind: ModalKind.sheet,
      () => showMenu<MenuChoice<T>>(
        context: context,
        position: RelativeRect.fromRect(under, Offset.zero & overlay.size),
        items: [
          for (final c in choices) ...[
            if (c.dividerBefore) const PopupMenuDivider(),
            PopupMenuItem<MenuChoice<T>>(
              key: c.key,
              value: c,
              child: _ChoiceLine<T>(choice: c, dense: true),
            ),
          ],
        ],
      ),
    );
  }
  chosen?.onChosen?.call();
  return chosen?.value;
}

/// A line's face: its mark, its words and, for the current one, a check.
class _ChoiceLine<T> extends StatelessWidget {
  const _ChoiceLine({required this.choice, this.dense = false, this.onTap});

  final MenuChoice<T> choice;
  final bool dense;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = choice.subtitle;
    return ListTile(
      key: onTap == null ? null : choice.key,
      contentPadding: dense ? EdgeInsets.zero : null,
      leading: choice.leading,
      title: Text(choice.label),
      subtitle: subtitle == null || subtitle.isEmpty ? null : Text(subtitle),
      selected: choice.checked,
      trailing: choice.checked ? const Icon(Icons.check) : null,
      onTap: onTap,
    );
  }
}

/// The phone's sheet of the same lines.
class _ChoiceSheet<T> extends StatelessWidget {
  const _ChoiceSheet({super.key, required this.choices});

  final List<MenuChoice<T>> choices;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ListView(
      shrinkWrap: true,
      children: [
        for (final c in choices) ...[
          if (c.dividerBefore) const Divider(),
          _ChoiceLine<T>(
            choice: c,
            onTap: () => Navigator.of(context).pop(c),
          ),
        ],
      ],
    ),
  );
}
