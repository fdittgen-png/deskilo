// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3072 — a form with a Save asks before it is left with edits that were
// never saved, and asks only then. One guard for every screen of that kind,
// so the question, its two answers and the moment it is asked do not differ
// per screen.
import 'dart:async' show scheduleMicrotask, unawaited;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/context_l10n.dart';
import '../session/task_context.dart';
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
    this.onDiscard,
    this.stepBack,
    super.key,
  });

  /// Whether the screen holds edits that were not saved.
  final bool Function() isDirty;
  final Listenable? refreshOn;

  /// Called once the person chose to drop the edits, for a screen that
  /// remembers them somewhere else as well.
  final VoidCallback? onDiscard;

  /// Where Back leads inside the screen (from one part of it to another);
  /// null where Back leaves it. Such a step drops nothing and asks nothing.
  final VoidCallback? stepBack;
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
  static final Set<UnsavedWork> _onScreen = {};

  /// The work that has its answer while a way out is followed, and how many ways out follow it.
  static final Map<UnsavedWork, int> _answered = {};

  /// Counts [work] among what is on screen, until [gone].
  static void shown(UnsavedWork work) => _onScreen.add(work);

  /// [work] has left the screen.
  static void gone(UnsavedWork work) => _onScreen.remove(work);

  static Future<bool>? _asking;

  /// True when the page may be left: no guard on screen holds unsaved work, or the person chose to drop it. A question
  /// already open is the answer to a second call (the router may ask again while it is open), never a silent "leave".
  /// [typedIn] is a page that holds typed text no guard knows of; null when there is none.
  static Future<bool> mayLeave({BuildContext? typedIn}) {
    if (_sendingAway > 0) return SynchronousFuture(true);
    final asking = _asking;
    if (asking != null) return asking;
    final context = _dirty.firstOrNull?.context ?? typedIn;
    if (context == null) return SynchronousFuture(true);
    final dirty = _dirty.toList();
    return _asking = confirmDiscardChanges(context).then((leave) {
      if (leave) {
        for (final work in dirty) {
          work.discard();
        }
        // a record and its list ask one after the other: the answer given to the first is the answer to both
        unawaited(_goReleased(() {}, dirty));
      }
      return leave;
    }).whenComplete(() => _asking = null);
  }

  /// How many changes of what the app lets the person see are being followed now.
  static int _sendingAway = 0;

  /// Runs [go], by which the app itself asks where the person may be (they signed out, the business or their rights
  /// changed): nobody chose to leave, so nothing is asked, until the router has followed it.
  static void sentAway(VoidCallback go) {
    _sendingAway++;
    try {
      go();
    } finally {
      unawaited(_followed().whenComplete(() => _sendingAway--));
    }
  }

  /// Ends once the router has followed what was just asked of it.
  static Future<void> _followed() async {
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
  }

  /// Whether a form on screen holds work that is not saved.
  static bool get holdUnsaved => _dirty.isNotEmpty;

  /// The guards on screen that hold unsaved work.
  static Iterable<UnsavedWork> get _dirty => _onScreen.where((w) => !_answered.containsKey(w) && w.holdsUnsaved);

  /// Leaves the page by [go] for somebody who is not on it, such as a guide: asks before unsaved work is lost on ANY
  /// page ([mayLeave], [typedIn]), whether or not its address asks on its way out, and asks once. False when the person
  /// stays.
  static Future<bool> leave(VoidCallback go, {BuildContext? typedIn}) {
    final dirty = _dirty.toList();
    if (dirty.isEmpty && typedIn == null && _asking == null) {
      go();
      return SynchronousFuture(true);
    }
    return _leaveAfter(mayLeave(typedIn: typedIn), go, dirty);
  }

  /// Runs [go] once [asked] allows it. The address's own exit asks the same guards again: until the page is gone they
  /// have their answer, and a page that stays after all asks anew.
  static Future<bool> _leaveAfter(
    Future<bool> asked,
    VoidCallback go,
    List<UnsavedWork> dirty,
  ) async {
    if (!await asked) return false;
    await _goReleased(go, dirty);
    return true;
  }

  /// Runs [go], which changes the address of the page on screen and stays on it (another part of the same form). The
  /// router may take the new address of a pushed page for a way out and ask; nothing is lost here, so nothing is asked.
  static Future<void> stay(VoidCallback go) => _goReleased(go, _dirty.toList());

  /// Runs [go] while [guards] ask nothing, until the router has followed it.
  static Future<void> _goReleased(VoidCallback go, List<UnsavedWork> guards) async {
    for (final guard in guards) {
      _answered.update(guard, (n) => n + 1, ifAbsent: () => 1);
    }
    go();
    await _followed();
    for (final guard in guards) {
      final left = (_answered.remove(guard) ?? 1) - 1;
      if (left > 0) _answered[guard] = left;
    }
  }
}

/// Work on screen that is lost when its page is left: the edits of a screen ([UnsavedChangesGuard]) or what was typed in
/// a task over a page. [LeaveGuards] asks for it before the router takes the page away.
abstract interface class UnsavedWork {
  /// Where the question is asked from.
  BuildContext get context;

  /// Whether something would be lost now.
  bool get holdsUnsaved;

  /// The person chose to drop it.
  void discard();
}

class _UnsavedChangesGuardState extends State<UnsavedChangesGuard> implements UnsavedWork {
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
    LeaveGuards.shown(this);
  }

  @override
  void dispose() {
    LeaveGuards.gone(this);
    super.dispose();
  }

  bool isDirty() => widget.isDirty();

  @override
  bool get holdsUnsaved => mounted && _active && !_released && widget.isDirty();

  @override
  void discard() {
    if (mounted) widget.onDiscard?.call();
  }

  Widget _scope(BuildContext context, Widget? child) => PopScope<Object?>(
    canPop: widget.stepBack == null && !isDirty(),
    onPopInvokedWithResult: (didPop, result) async {
      if (didPop) return;
      final stepBack = widget.stepBack;
      if (stepBack != null) {
        stepBack();
        return;
      }
      final navigator = Navigator.of(context);
      if (await confirmDiscardChanges(context) && navigator.mounted) {
        _released = true;
        widget.onDiscard?.call();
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
/// changes, or when they signed out or changed the business meanwhile; false
/// on "Keep editing" or when the question was dismissed.
Future<bool> confirmDiscardChanges(BuildContext context) async =>
    await showAppDialog<bool>(context: context, builder: (_) => const _LeaveQuestion()) ?? false;

/// The window of [confirmDiscardChanges]. The work belongs to the person and the business it was typed in: once either
/// changes there is nothing left to keep, and the question closes as "leave".
class _LeaveQuestion extends StatefulWidget {
  const _LeaveQuestion();

  @override
  State<_LeaveQuestion> createState() => _LeaveQuestionState();
}

class _LeaveQuestionState extends State<_LeaveQuestion> {
  ProviderSubscription<String>? _session;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // a screen shown without the app's providers has no session to follow
    if (_session != null || context.findAncestorWidgetOfExactType<UncontrolledProviderScope>() == null) return;
    final providers = ProviderScope.containerOf(context, listen: false);
    final asked = providers.read(taskContextTokenProvider);
    _session = providers.listen(taskContextTokenProvider, (_, now) {
      if (now != asked) scheduleMicrotask(_leave);
    });
  }

  /// Answers "leave", whatever lies over the question.
  void _leave() {
    final route = mounted ? ModalRoute.of(context) : null;
    if (route != null && route.isActive) Navigator.of(context).removeRoute(route, true);
  }

  @override
  void dispose() {
    _session?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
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
    );
  }
}
