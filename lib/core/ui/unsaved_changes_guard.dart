// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3072 — a form with a Save asks before it is left with edits that were
// never saved, and asks only then. One guard for every screen of that kind,
// so the question, its two answers and the moment it is asked do not differ
// per screen.
import 'package:flutter/material.dart';

import '../l10n/context_l10n.dart';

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
    this.route,
    super.key,
  });

  /// Whether the screen holds edits that were not saved.
  final bool Function() isDirty;
  final Listenable? refreshOn;
  final Widget child;

  /// #4646 -- the route that shows the screen: a route whose `onExit` calls [leaveRoute] asks the same question when
  /// it is left by a menu entry, a link or the browser's back.
  final String? route;

  @override
  State<UnsavedChangesGuard> createState() => _UnsavedChangesGuardState();
}

class _UnsavedChangesGuardState extends State<UnsavedChangesGuard> {
  /// Set once the person chose to leave: the route's exit does not ask a second time.
  bool _leaving = false;

  bool _dirty() => !_leaving && widget.isDirty();

  @override
  void initState() {
    super.initState();
    if (widget.route case final route?) _unsaved[route] = _dirty;
  }

  @override
  void dispose() {
    if (widget.route case final route? when identical(_unsaved[route], _dirty)) {
      _unsaved.remove(route);
    }
    super.dispose();
  }

  Widget _scope(BuildContext context, Widget? child) => PopScope<Object?>(
    canPop: !_dirty(),
    onPopInvokedWithResult: (didPop, result) async {
      if (didPop) return;
      final navigator = Navigator.of(context);
      if (await confirmDiscardChanges(context) && navigator.mounted) {
        _leaving = true;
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

/// #4646 -- the screens holding unsaved edits now, by the route that shows them.
final _unsaved = <String, bool Function()>{};

/// For a route's `onExit`: true to leave. A screen of [route] holding unsaved edits first asks the guard's question.
Future<bool> leaveRoute(BuildContext context, String route) async {
  final dirty = _unsaved[route];
  if (dirty == null || !dirty()) return true;
  return confirmDiscardChanges(context);
}

/// The question: true when the person chose to leave and drop the
/// changes, false on "Keep editing" or when the question was dismissed.
Future<bool> confirmDiscardChanges(BuildContext context) async {
  final l10n = context.l10n;
  final leave = await showDialog<bool>(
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
