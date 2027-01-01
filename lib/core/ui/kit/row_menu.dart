// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3611 -- a row's actions, declared once. The ⋯ button, a right click,
// a long press, the context-menu key and Shift+F10 all open the same
// menu with the same entries, so nothing a phone reaches by a gesture is
// out of reach of a mouse or a keyboard. A swipe on the same row calls
// the same [RowAction.onSelected]: there is one definition of what an
// action does, whichever way it is started.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../theme/app_spacing.dart';
import '../../trace/trace_logger.dart';
import '../mouse_presence.dart';
import '../open_modal.dart';
import 'kit_metrics.dart';

/// One entry of a row's menu.
@immutable
class RowAction {
  const RowAction({
    required this.id,
    required this.label,
    required this.onSelected,
    this.icon,
    this.destructive = false,
    this.disabledReason,
  });

  /// Stable within the row; the entry's key is `<keyPrefix>-<id>`.
  final String id;
  final String label;
  final IconData? icon;

  /// Drawn in the error colour: the action destroys something.
  final bool destructive;

  /// Why the action is not allowed here. Non-null disables the entry and
  /// says so under its label, rather than hiding it: a missing entry
  /// leaves the person searching, a greyed one with its reason does not.
  final String? disabledReason;

  /// What the action does. A swipe on the same row calls this too.
  final FutureOr<void> Function() onSelected;

  bool get enabled => disabledReason == null;
}

/// Something a row says that its page has no room for ("Total", its amount): it stands at the head of the row's menu, where
/// a finger, a pointer, the keyboard and a screen reader all come to it. It is read, never chosen.
@immutable
class RowFact {
  const RowFact({required this.id, required this.label, required this.value});

  /// Stable within the row; the fact's key is `<keyPrefix>-fact-<id>`.
  final String id;
  final String label;
  final Widget value;
}

/// When the row shows its ⋯ button.
enum RowMenuButton {
  /// Always: the row has room and its actions are worth seeing.
  always,

  /// While a mouse hovers the row or the keyboard focus is inside it. A
  /// phone sees no button; the long press opens the same menu.
  onHover,

  /// Like [onHover], but over the end of the row: nothing in the row moves when it comes. What stands there makes room for
  /// it by [RowMenuShown].
  over,

  /// Never: the row draws its own ⋯, sized to the row, and calls
  /// [RowMenuState.open] (a dense desk table, whose rows are 36 high with a
  /// mouse). Every other way into the menu stays.
  none,
}

/// Wraps a row so every way of asking for its actions opens one menu.
class RowMenu extends StatefulWidget {
  const RowMenu({
    super.key,
    required this.actions,
    required this.keyPrefix,
    required this.child,
    this.facts = const [],
    this.buttonKey,
    this.button = RowMenuButton.always,
    this.buttonFirst = false,
    this.expand = true,
    this.focusable = false,
    this.tooltip,
    this.fullTarget = false,
    this.pressed = true,
    this.opens,
  });

  /// The row's actions, in menu order.
  final List<RowAction> actions;

  /// What stands above them; a row with facts and no action opens its menu for them alone.
  final List<RowFact> facts;

  /// Entry keys are `<keyPrefix>-<action id>`.
  final String keyPrefix;
  final Widget child;

  /// The ⋯ button's key; `<keyPrefix>-more` when null.
  final Key? buttonKey;
  final RowMenuButton button;

  /// The button before the row instead of after it (a message of mine,
  /// whose free side is the leading one).
  final bool buttonFirst;

  /// The row fills the width (a list row); false keeps it as wide as its
  /// content (a chat bubble).
  final bool expand;

  /// The row itself takes keyboard focus. A row whose child is already
  /// focusable (a `ListTile` with `onTap`) leaves this false: the keys
  /// reach the menu from the focused child.
  final bool focusable;

  /// #3947 — the ⋯ button as a target of the kit's minimum size, for a
  /// menu outside a records table (a message's). In a table row it keeps
  /// the row's compact size (false).
  final bool fullTarget;

  /// The button's tooltip; the platform's "More options" when null.
  final String? tooltip;

  /// Whether a long press opens the menu too; not where a press picks the row up to carry it, and its ⋯ is always there.
  final bool pressed;

  /// What the button, a press and the keys open in place of the menu: a page's own, richer one. [actions] stay what a
  /// screen reader offers.
  final VoidCallback? opens;

  @override
  State<RowMenu> createState() => RowMenuState();
}

/// Whether the button of a [RowMenu] stands over the end of its row now ([RowMenuButton.over]).
class RowMenuShown extends InheritedWidget {
  const RowMenuShown({super.key, required this.shown, required super.child});

  final bool shown;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RowMenuShown>()?.shown ?? false;

  @override
  bool updateShouldNotify(RowMenuShown old) => shown != old.shown;
}

class RowMenuState extends State<RowMenu> {
  bool _hovered = false;
  bool _focused = false;

  /// The row keeps its state when the button comes and goes.
  final GlobalKey _row = GlobalKey();

  void _hover(bool hovered) {
    if (widget.button != RowMenuButton.onHover && widget.button != RowMenuButton.over || _hovered == hovered) return;
    setState(() => _hovered = hovered);
  }

  /// Opens the menu: under [at] (a global position) for a click or a
  /// press, over [anchor] for the button or a key. Asked twice at once it
  /// opens once, and the chosen action runs once.
  Future<void> open({Offset? at, BuildContext? anchor}) async {
    if (widget.opens case final opens?) return opens();
    if (widget.actions.isEmpty && widget.facts.isEmpty) return;
    final navigator = Navigator.of(context);
    final overlay = navigator.overlay!.context.findRenderObject()! as RenderBox;
    final Rect rect;
    if (at != null) {
      rect = overlay.globalToLocal(at) & Size.zero;
    } else {
      final box = (anchor ?? context).findRenderObject()! as RenderBox;
      rect = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
    }
    final chosen = await openModal<RowAction>(
      context, kind: ModalKind.menu,
      () => showMenu<RowAction>(
        context: context,
        position: RelativeRect.fromRect(rect, Offset.zero & overlay.size),
        items: [
          if (widget.facts.isNotEmpty) _RowFacts(widget.facts, keyPrefix: widget.keyPrefix),
          if (widget.facts.isNotEmpty && widget.actions.isNotEmpty) const PopupMenuDivider(),
          for (final action in widget.actions) _entry(action),
        ],
      ),
    );
    if (chosen == null || !chosen.enabled) return;
    await _run(chosen);
  }

  /// Runs [action]. A gesture starts it and nobody awaits it, so what it
  /// throws is recorded here and never becomes an uncaught error.
  Future<void> _run(RowAction action) async {
    try {
      await action.onSelected();
    } on Object catch (error, stackTrace) {
      TraceLogger.instance.error(
        'ui',
        'the row action ${action.id} failed',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  PopupMenuItem<RowAction> _entry(RowAction action) {
    final theme = Theme.of(context);
    final color = !action.enabled
        ? theme.disabledColor
        : action.destructive
        ? theme.colorScheme.error
        : null;
    final reason = action.disabledReason;
    return PopupMenuItem<RowAction>(
      key: ValueKey('${widget.keyPrefix}-${action.id}'),
      value: action,
      enabled: action.enabled,
      child: Row(
        children: [
          if (action.icon != null) ...[
            Icon(action.icon, color: color),
            const SizedBox(width: RowMenuMetrics.iconGap),
          ],
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(action.label, style: TextStyle(color: color)),
                if (reason != null)
                  Text(
                    reason,
                    key: ValueKey('${widget.keyPrefix}-${action.id}-reason'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final asked =
        key == LogicalKeyboardKey.contextMenu ||
        (key == LogicalKeyboardKey.f10 &&
            HardwareKeyboard.instance.isShiftPressed);
    if (!asked) return KeyEventResult.ignored;
    unawaited(open());
    return KeyEventResult.handled;
  }

  Widget _moreButton() => Builder(
    builder: (buttonContext) => IconButton(
      key: widget.buttonKey ?? ValueKey('${widget.keyPrefix}-more'),
      tooltip:
          widget.tooltip ?? MaterialLocalizations.of(context).moreButtonTooltip,
      visualDensity: widget.fullTarget
          ? VisualDensity.standard
          : VisualDensity.compact,
      constraints: widget.fullTarget
          ? const BoxConstraints(
              minWidth: KitMetrics.minTarget,
              minHeight: KitMetrics.minTarget,
            )
          : null,
      iconSize: RowMenuMetrics.buttonIcon,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      onPressed: () => unawaited(open(anchor: buttonContext)),
      icon: const Icon(Icons.more_horiz),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final row = GestureDetector(
      // #3614 — a secondary-only tap recognizer still announces a tap that
      // does nothing, an unnamed control; the menu reaches a screen reader
      // through its custom actions below.
      excludeFromSemantics: true,
      onSecondaryTapUp: (details) =>
          unawaited(open(at: details.globalPosition)),
      // parity: ${widget.keyPrefix}-more
      onLongPressStart: widget.pressed ? (details) => unawaited(open(at: details.globalPosition)) : null,
      child: widget.child,
    );
    final semantic = Semantics(
      customSemanticsActions: {
        for (final action in widget.actions)
          if (action.enabled)
            CustomSemanticsAction(label: action.label): () =>
                unawaited(_run(action)),
      },
      child: row,
    );
    final kept = KeyedSubtree(key: _row, child: semantic);
    final withButton = MousePresence(
      builder: (context, mouse, _) {
        final show = switch (widget.button) {
          RowMenuButton.always => true,
          RowMenuButton.onHover || RowMenuButton.over => (mouse && _hovered) || _focused,
          RowMenuButton.none => false,
        };
        if (widget.button == RowMenuButton.over) {
          return Stack(
            children: [
              RowMenuShown(shown: show, child: kept),
              if (show) PositionedDirectional(top: 0, end: RowMenuMetrics.overEnd, child: _moreButton()),
            ],
          );
        }
        if (!show) return kept;
        final body = widget.expand
            ? Expanded(child: kept)
            : Flexible(child: kept);
        return Row(
          mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
          children: widget.buttonFirst
              ? [_moreButton(), body]
              : [body, _moreButton()],
        );
      },
    );
    return Focus(
      canRequestFocus: widget.focusable,
      skipTraversal: !widget.focusable,
      onFocusChange: (focused) => setState(() => _focused = focused),
      onKeyEvent: _onKey,
      child: MouseRegion(
        // Only a button that follows the pointer needs the rebuild.
        onEnter: (_) => _hover(true),
        onExit: (_) => _hover(false),
        child: withButton,
      ),
    );
  }
}

/// The facts at the head of a row's menu, each under its label.
class _RowFacts extends PopupMenuEntry<RowAction> {
  const _RowFacts(this.facts, {required this.keyPrefix});

  final List<RowFact> facts;
  final String keyPrefix;

  /// What the menu reckons with to place itself: at least a target for each fact.
  @override
  double get height => facts.length * KitMetrics.minTarget;

  @override
  bool represents(RowAction? value) => false;

  @override
  State<_RowFacts> createState() => _RowFactsState();
}

class _RowFactsState extends State<_RowFacts> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.xs,
        children: [
          for (final fact in widget.facts)
            MergeSemantics(
              key: ValueKey('${widget.keyPrefix}-fact-${fact.id}'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(fact.label, style: muted),
                  // read here; its control, where it has one, works in the record
                  ExcludeFocus(
                    child: IgnorePointer(
                      child: DefaultTextStyle.merge(style: theme.textTheme.bodyMedium, child: fact.value),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The menu's layout numbers.
abstract final class RowMenuMetrics {
  /// Between an entry's icon and its label.
  static const double iconGap = 12;

  /// The ⋯ glyph: smaller than a toolbar icon, it sits beside content.
  static const double buttonIcon = 18;

  /// Between the end of the row and a button that stands over it.
  static const double overEnd = 8;
}
