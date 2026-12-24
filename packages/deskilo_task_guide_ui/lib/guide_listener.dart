// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a running guide is told of the controls a person uses. A recording
// notes taps; a guide has to notice the same work done by pointer, by
// keyboard or by a screen reader, so it listens to each of these doors and
// tells one press once. A switch, a checkbox and a chip count by their
// change, a field by what it holds when the person goes on. Reads only.
import 'dart:async';

import 'package:deskilo_task_recording/task_log.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';

import 'capture_ports.dart';
import 'control_names.dart';
import 'toggle_capture.dart';
import 'ui_tree.dart';

/// Tells the running guide, if there is one, which control was used and
/// which field was filled in.
class GuideListener {
  /// A listener that tells [follower], in the words of [actions] and [names].
  GuideListener({
    required this.follower,
    required this.protectedNow,
    required this.actions,
    required this.names,
    required this.log,
  });

  /// Who follows now, asked at each use of a control; null while nobody does.
  final ControlFollower? Function() follower;

  /// What the host calls each thing a person can do.
  final CaptureActions actions;

  /// What the host calls its controls.
  final ControlNames names;

  /// Where it is noted that a guide could not be told.
  final TaskLog log;

  /// Whether the screen on top is protected or the recorder's own.
  final bool Function() protectedNow;

  /// How long a switch may take to change: some wait for the server.
  static const _changeWithin = Duration(seconds: 10);

  /// The field last told to the guide and what it held: going on to another
  /// control and then really leaving the field is one entry, not two.
  (FocusNode, String)? _told;

  /// The switches whose change is being waited for.
  final Set<Element> _watched = {};

  /// Tells of the press whose handlers are running; null when none waits.
  VoidCallback? _pressInHand;

  /// Sees every activation by keyboard; the app's root [Actions] carries it.
  late final ActionDispatcher dispatcher = _ActivationDispatcher(_activated);

  /// Null while no guide runs or the screen is none of its business.
  ControlFollower? get _guide => protectedNow() ? null : follower();

  /// Starts hearing what a screen reader does.
  void attach() =>
      SemanticsBinding.instance.addSemanticsActionListener(_onSemantics);

  /// Stops hearing it.
  void detach() =>
      SemanticsBinding.instance.removeSemanticsActionListener(_onSemantics);

  // ── the three ways to use a control ─────────────────────────────────

  /// A pointer was released over [hit], before the controls react to it.
  void onPointer(HitTestResult hit) => _safely(() {
    if (_guide == null) return;
    final control = controlAt(hit);
    if (control != null) _pressed(control);
  });

  /// The focused control at [focus] is about to be activated by a key.
  void _activated(BuildContext? focus) => _safely(() {
    if (_guide == null || focus is! Element || !focus.mounted) return;
    _pressed(tapDetectorWithin(focus) ?? toggleAbove(focus) ?? focus);
  });

  /// A screen reader is about to perform [event]. It names a node of the
  /// semantics tree, which knows its place but not its widget: the control is
  /// the one at that place whose size fits best.
  void _onSemantics(SemanticsActionEvent event) => _safely(() {
    if (event.type != SemanticsAction.tap || _guide == null) return;
    final rect = SemanticsBinding.instance
        .getRectOfSemanticsNodeInViewCoordinates(event.viewId, event.nodeId);
    if (rect == null) return;
    final hit = HitTestResult();
    WidgetsBinding.instance.hitTestInView(hit, rect.center, event.viewId);
    final control = _bestFit(rect, [
      ...tapDetectorsIn(hit),
      ?toggleElementAt(hit),
    ]);
    if (control != null) _pressed(control);
  });

  /// The one of [controls] that covers [rect] most exactly.
  Element? _bestFit(Rect rect, List<Element> controls) {
    Element? best;
    var bestFit = 0.0;
    for (final control in controls) {
      final box = control.renderObject;
      if (box is! RenderBox || !box.hasSize) continue;
      final bounds = MatrixUtils.transformRect(
        box.getTransformTo(null),
        Offset.zero & box.size,
      );
      final shared = bounds.intersect(rect);
      if (shared.width <= 0 || shared.height <= 0) continue;
      final both = shared.width * shared.height;
      final fit =
          both /
          (bounds.width * bounds.height + rect.width * rect.height - both);
      if (fit > bestFit) (best, bestFit) = (control, fit);
    }
    return best;
  }

  // ── what counts ─────────────────────────────────────────────────────

  /// [control] is used now. The field the person comes from is told first,
  /// then the press: a switch once it changed, anything else after its own
  /// handlers ran or before the command they start, as the recorder orders them.
  void _pressed(Element control) {
    final key = keyedAncestor(control)?.key;
    if (names.isOwn(key)) return;
    _fieldLeftFor(control);
    final guide = _guide;
    void tell() =>
        guide?.step(actions.tap, target: names.nameOf(key));

    final toggle = toggleAbove(control);
    if (toggle == null) {
      _pressInHand = tell;
      scheduleMicrotask(_tellPress);
    } else {
      _whenChanged(toggle, tell);
    }
  }

  /// Tells of the press in hand, once.
  void _tellPress() {
    final tell = _pressInHand;
    _pressInHand = null;
    if (tell != null) _safely(tell);
  }

  /// A command is about to be told, and what the person did for it comes first:
  /// the press that starts it or, when the key of the keyboard sent what they
  /// [typed], the field they are still in.
  void beforeCommand({required bool typed}) {
    if (_pressInHand != null) return _tellPress();
    final node = FocusManager.instance.primaryFocus;
    final context = node?.context;
    if (typed && node != null && context is Element && context.mounted) {
      _safely(() => _fieldDone(node, context));
    }
  }

  /// Runs [tell] when [toggle] shows another state than now. It looks after
  /// each frame the app draws anyway; no frame is asked for.
  void _whenChanged(Element toggle, VoidCallback tell) {
    if (!_watched.add(toggle)) return;
    final before = toggleStateOf(toggle)?.on;
    final waited = Stopwatch()..start();
    void look(Duration _) {
      if (!toggle.mounted || waited.elapsed > _changeWithin) {
        _watched.remove(toggle);
      } else if (toggleStateOf(toggle)?.on != before) {
        _watched.remove(toggle);
        _safely(tell);
      } else {
        SchedulerBinding.instance.addPostFrameCallback(look);
      }
    }

    SchedulerBinding.instance.addPostFrameCallback(look);
  }

  /// The person uses [next]: a field that still has the focus, as it keeps it
  /// on a touch screen, is finished with. Pressing into the field itself is not.
  void _fieldLeftFor(Element next) {
    final node = FocusManager.instance.primaryFocus;
    final context = node?.context;
    if (node == null || context is! Element || !context.mounted) return;
    if (!isWithin(context, next)) _fieldDone(node, context);
  }

  /// The focus left the field of [node], shown at [context].
  void onFieldLeft(FocusNode node, Element context) {
    _fieldDone(node, context);
    _told = null;
  }

  /// Tells the guide of the filled-in field of [node], once for what it holds.
  void _fieldDone(FocusNode node, Element context) {
    final text = context
        .findAncestorWidgetOfExactType<EditableText>()
        ?.controller
        .text;
    if (text == null || text.trim().isEmpty || _told == (node, text)) return;
    final key = keyedAncestor(context, control: false)?.key;
    if (names.isOwn(key)) return;
    _told = (node, text);
    _guide?.step(actions.commitField, target: names.nameOf(key));
  }

  /// A guide that cannot hear must never stop the control from working.
  void _safely(VoidCallback body) {
    try {
      body();
    } on Object catch (e, st) {
      log.warn('guide_not_told', error: e, stackTrace: st);
    }
  }
}

/// Dispatches like the framework's own dispatcher and says beforehand when a
/// key activates the focused control.
class _ActivationDispatcher extends ActionDispatcher {
  const _ActivationDispatcher(this.onActivate);

  /// Told the place of the focused control, before it reacts.
  final void Function(BuildContext? focus) onActivate;

  @override
  Object? invokeAction(
    covariant Action<Intent> action,
    covariant Intent intent, [
    BuildContext? context,
  ]) {
    _tell(intent, context);
    return super.invokeAction(action, intent, context);
  }

  @override
  (bool, Object?) invokeActionIfEnabled(
    covariant Action<Intent> action,
    covariant Intent intent, [
    BuildContext? context,
  ]) {
    if (_enabled(action, intent, context)) _tell(intent, context);
    return super.invokeActionIfEnabled(action, intent, context);
  }

  bool _enabled(Action<Intent> action, Intent intent, BuildContext? context) =>
      action is ContextAction<Intent>
      ? action.isEnabled(intent, context)
      : action.isEnabled(intent);

  void _tell(Intent intent, BuildContext? context) {
    final at = context ?? primaryFocus?.context;
    if (_activates(intent, at)) onActivate(at);
  }

  /// Whether [intent] presses the control at [at]. Space stands for several
  /// intents, of which the first that the control knows is carried out.
  bool _activates(Intent intent, BuildContext? at) {
    if (intent is! PrioritizedIntents) {
      return intent is ActivateIntent || intent is ButtonActivateIntent;
    }
    if (at == null) return false;
    for (final candidate in intent.orderedIntents) {
      final action = Actions.maybeFind<Intent>(at, intent: candidate);
      if (action != null && _enabled(action, candidate, at)) {
        return _activates(candidate, at);
      }
    }
    return false;
  }
}
