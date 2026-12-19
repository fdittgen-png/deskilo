// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3072 — a form with a Save asks before it is left with edits that were
// never saved, and asks only then. One guard for every screen of that kind,
// so the question, its two answers and the moment it is asked do not differ
// per screen.
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/material.dart';

import '../l10n/context_l10n.dart';
import 'open_modal.dart';

/// Wraps a screen: while [isDirty] says so, leaving it (back button, back
/// gesture, route pop) first asks "Leave with unsaved changes?"; clean, it
/// leaves at once. "Keep editing" stays, "Discard changes" leaves.
///
/// A screen whose fields live in controllers does not rebuild when one is
/// typed in: it passes them as [refreshOn], and only this guard (never the
/// [child]) is rebuilt with each change.
class UnsavedChangesGuard extends StatefulWidget {
  const UnsavedChangesGuard({
    required this.isDirty,
    required this.child,
    this.refreshOn,
    super.key,
  });

  /// Whether the screen holds edits that were not saved.
  final bool Function() isDirty;
  final Listenable? refreshOn;
  final Widget child;

  /// #4795 -- whether [context] is inside a guard. A task inside one (a long
  /// task's page) leaves the leave question to it, so it is asked once.
  static bool around(BuildContext context) =>
      context.findAncestorStateOfType<_UnsavedChangesGuardState>() != null;

  @override
  State<UnsavedChangesGuard> createState() => _UnsavedChangesGuardState();
}

/// #4686 -- the guards on screen, so a page left by the router (a menu entry, a link, the browser) asks as Back does:
/// a guarded route's `onExit` calls [mayLeave].
abstract final class LeaveGuards {
  static final Set<_UnsavedChangesGuardState> _onScreen = {};
  static Future<bool>? _asking;

  /// True when the page may be left: no guard on screen holds unsaved work, or the person chose to drop it. A question
  /// already open is the answer to a second call (the router may ask again while it is open), never a silent "leave".
  static Future<bool> mayLeave() {
    final asking = _asking;
    if (asking != null) return asking;
    final dirty = _onScreen.where((g) => g.mounted && g._active && !g._released && g.widget.isDirty()).firstOrNull;
    if (dirty == null) return SynchronousFuture(true);
    return _asking = confirmDiscardChanges(dirty.context).whenComplete(() => _asking = null);
  }
}

class _UnsavedChangesGuardState extends State<UnsavedChangesGuard> {
  /// Set once the person chose to drop the changes: the leaving that follows asks nothing more.
  bool _released = false;

  /// False while the page is moved in the tree (a window resized from wide to narrow): the router may then process the
  /// same address again, which is no leaving and asks nothing.
  bool _active = true;

  @override
  void deactivate() {
    _active = false;
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _active = true;
  }

  @override
  void initState() {
    super.initState();
    LeaveGuards._onScreen.add(this);
  }

  @override
  void dispose() {
    LeaveGuards._onScreen.remove(this);
    super.dispose();
  }

  bool isDirty() => widget.isDirty();

  Widget _scope(BuildContext context, Widget? child) => PopScope<Object?>(
    canPop: !isDirty(),
    onPopInvokedWithResult: (didPop, result) async {
      if (didPop) return;
      final navigator = Navigator.of(context);
      if (await confirmDiscardChanges(context) && navigator.mounted) {
        _released = true;
        navigator.pop(result);
      }
    },
    child: child!,
  );

  @override
  Widget build(BuildContext context) {
    final listenable = widget.refreshOn;
    if (listenable == null) return _scope(context, widget.child);
    return ListenableBuilder(
      listenable: listenable,
      builder: _scope,
      child: widget.child,
    );
  }
}

/// The question: true when the person chose to leave and drop the
/// changes, false on "Keep editing" or when the question was dismissed.
Future<bool> confirmDiscardChanges(BuildContext context) async {
  final l10n = context.l10n;
  final leave = await showAppDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('unsaved-changes-dialog'),
      title: Text(l10n.unsavedChangesTitle),
      content: Text(l10n.unsavedChangesBody),
      actions: [
        TextButton(
          key: const ValueKey('unsaved-changes-keep'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.unsavedChangesKeep),
        ),
        FilledButton(
          key: const ValueKey('unsaved-changes-discard'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.unsavedChangesDiscard),
        ),
      ],
    ),
  );
  return leave ?? false;
}
