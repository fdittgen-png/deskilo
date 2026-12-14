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
import 'dart:async';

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
    this.enabled = true,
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

  /// False draws the line greyed and leaves it unchosen: a heading over the
  /// lines after it, or an action with nothing to do now.
  final bool enabled;

  /// Run once the menu or the sheet has closed on this line.
  final VoidCallback? onChosen;
}

/// Shows [choices] as a menu under [anchor] (the control that asked, the
/// [context] itself when null) at the desk, or as a bottom sheet keyed
/// [sheetKey] on a phone. Answers the chosen line's value, after running
/// its [MenuChoice.onChosen]; null when nothing was chosen.
///
/// The desk's menu opens on the nearest overlay, so a control of the desk's
/// own frame (the sidebar, drawn around the navigator) opens it too.
Future<T?> showChoiceMenu<T>(
  BuildContext context,
  List<MenuChoice<T>> choices, {
  BuildContext? anchor,
  Key? sheetKey,
}) async {
  final phone =
      WindowClass.of(context) == WindowClass.compact &&
      Navigator.maybeOf(context) != null;
  final chosen = phone
      ? await showAppSheet<MenuChoice<T>>(
          context: context,
          showDragHandle: true,
          builder: (sheet) => _ChoiceSheet<T>(key: sheetKey, choices: choices),
        )
      : await openModal<MenuChoice<T>>(
          context,
          kind: ModalKind.sheet,
          () => _menuUnder<T>(anchor ?? context, choices),
        );
  chosen?.onChosen?.call();
  return chosen?.value;
}

/// The menu of [choices] under [anchor], on the nearest overlay; the line
/// chosen, null when it closes on nothing. The focus goes back where it was.
Future<MenuChoice<T>?> _menuUnder<T>(
  BuildContext anchor,
  List<MenuChoice<T>> choices,
) {
  final overlay = Overlay.of(anchor);
  final box = anchor.findRenderObject()! as RenderBox;
  final space = overlay.context.findRenderObject()! as RenderBox;
  final rect = box.localToGlobal(Offset.zero, ancestor: space) & box.size;
  final back = FocusManager.instance.primaryFocus;
  final done = Completer<MenuChoice<T>?>();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => Positioned.fromRect(
      rect: rect,
      child: _OpenMenu<T>(
        choices: choices,
        onClosed: (chosen) {
          if (done.isCompleted) return;
          done.complete(chosen);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            entry.remove();
            if (back != null && back.context != null) back.requestFocus();
          });
        },
      ),
    ),
  );
  overlay.insert(entry);
  return done.future;
}

/// A menu that opens as soon as it is laid out, under the box it fills,
/// with the focus on its first line (Escape and the arrows work at once).
class _OpenMenu<T> extends StatefulWidget {
  const _OpenMenu({required this.choices, required this.onClosed});

  final List<MenuChoice<T>> choices;
  final ValueChanged<MenuChoice<T>?> onClosed;

  @override
  State<_OpenMenu<T>> createState() => _OpenMenuState<T>();
}

class _OpenMenuState<T> extends State<_OpenMenu<T>> {
  final _controller = MenuController();
  final _first = FocusNode();
  MenuChoice<T>? _chosen;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _controller.open();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _first.requestFocus();
      });
    });
  }

  @override
  void dispose() {
    _first.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MenuAnchor(
    controller: _controller,
    onClose: () => widget.onClosed(_chosen),
    menuChildren: [
      for (final (i, c) in widget.choices.indexed) ...[
        if (c.dividerBefore) const Divider(),
        MenuItemButton(
          key: c.key,
          focusNode: i == 0 ? _first : null,
          // The line is recorded before the menu closes, so the close
          // answers it.
          closeOnActivate: false,
          leadingIcon: c.leading,
          trailingIcon: c.checked ? const Icon(Icons.check) : null,
          onPressed: c.enabled
              ? () {
                  _chosen = c;
                  _controller.close();
                }
              : null,
          child: Semantics(
            selected: c.checked,
            child: _menuWords(context, c),
          ),
        ),
      ],
    ],
    child: const SizedBox.expand(),
  );
}

/// A menu line's words: its label, and under it its subtitle.
Widget _menuWords<T>(BuildContext context, MenuChoice<T> c) {
  final subtitle = c.subtitle;
  if (subtitle == null || subtitle.isEmpty) return Text(c.label);
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(c.label),
      Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

/// A sheet line: its mark, its words and, for the current one, a check.
class _ChoiceLine<T> extends StatelessWidget {
  const _ChoiceLine({required this.choice, required this.onTap});

  final MenuChoice<T> choice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = choice.subtitle;
    return ListTile(
      key: choice.key,
      leading: choice.leading,
      title: Text(choice.label),
      subtitle: subtitle == null || subtitle.isEmpty ? null : Text(subtitle),
      selected: choice.checked,
      enabled: choice.enabled,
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

/// #4795 -- the control that opens a [showChoiceMenu]: [child] as its face
/// (a chip, a worded button, a mark), or the [icon] as an icon button, and
/// under it the [choices] as they are when it is pressed. Choosing a line
/// answers its value to [onSelected]; a line that only acts runs its
/// [MenuChoice.onChosen].
class ChoiceMenuButton<T> extends StatelessWidget {
  const ChoiceMenuButton({
    super.key,
    required this.choices,
    this.onSelected,
    this.child,
    this.icon,
    this.tooltip,
    this.enabled = true,
  });

  /// The lines, read when the menu opens.
  final List<MenuChoice<T>> Function() choices;
  final ValueChanged<T>? onSelected;

  /// The face; null draws [icon] (the platform's ⋮ when that is null too).
  /// [tooltip] names it; "Show menu" when null.
  final Widget? child;
  final Widget? icon;
  final String? tooltip;

  /// False while there is nothing to choose: the face stays, greyed.
  final bool enabled;

  Future<void> _open(BuildContext context) async {
    final chosen = await showChoiceMenu<T>(context, choices());
    if (chosen != null) onSelected?.call(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final press = enabled ? () => _open(context) : null;
    // Named as a platform menu button is: its tooltip, else "Show menu".
    final message =
        tooltip ?? MaterialLocalizations.of(context).showMenuTooltip;
    final face = child;
    if (face == null) {
      return IconButton(
        tooltip: message,
        onPressed: press,
        icon: icon ?? Icon(Icons.adaptive.more),
      );
    }
    return Tooltip(
      message: message,
      child: InkWell(onTap: press, child: face),
    );
  }
}
