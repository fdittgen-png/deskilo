// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one place that says what happens in the app: which step a person took,
// which command they gave and what came of it, which window opened. Screens
// and the guarded path report here; the task recorder and the guide player
// listen, and neither side knows the other. Any number of listeners hear the
// same thing at the same time.
//
// A report never throws, never waits and changes nothing about what it
// reports: a listener that fails is logged and the next one still hears.
// Without a listener a report does nothing and creates nothing.
import 'package:deskilo_task_recording/step_values.dart';

import '../trace/trace_logger.dart';

/// Something a person did, in the words of the feature it belongs to.
class TaskStep {
  /// A step with the id [action]; everything else is optional detail.
  const TaskStep(
    this.action, {
    this.target,
    this.payload = const {},
    this.values = StepValues.none,
  });

  /// The id of the action, from the feature's own list.
  final String action;

  /// What it was done to, by a listed name; never an id of a record.
  final String? target;

  /// Categories that describe it, never a person or a record.
  final Map<String, Object?> payload;

  /// What was entered or chosen, for a listener that may keep values.
  final StepValues values;
}

/// Hears what happens in the app. A listener overrides what it is interested
/// in; the rest passes it by.
abstract mixin class TaskListener {
  /// Whether it follows each control, field and page a person uses, and not
  /// only what the features report ([TaskObserver.followers]).
  bool get followsControls => false;

  /// Whether it knows of typed text that is not saved yet.
  bool get holdsUnsavedText => false;

  /// The person did [step], which has no result to wait for.
  void step(TaskStep step) {}

  /// The person gave the command [step], which has not run yet. The answer is
  /// handed back with the [result]; null when this listener wants none.
  Object? attempt(TaskStep step) => null;

  /// The command it answered with [token] ended with [outcome].
  void result(
    Object token,
    String outcome, {
    Map<String, Object?> payload = const {},
  }) {}

  /// A guarded action is about to run, named as in the trace. The answer is
  /// handed back in [ended]; null when this listener does not follow it.
  Object? started(String domain, String message) => null;

  /// The guarded action it answered with [token] is over: with [error] when
  /// it failed, [pending] when a policy held it for a decision.
  void ended(Object token, {Object? error, bool pending = false}) {}

  /// A dialog, a sheet or a menu was opened or closed.
  void windowChanged({required bool opened}) {}
}

/// The observer of this app: one for every screen, whoever listens.
final TaskObserver taskObserver = TaskObserver();

/// Passes what is reported on to all who listen.
class TaskObserver {
  final List<_Listening> _all = [];

  /// Lets [listener] hear from now on, until the returned function is called.
  void Function() listen(TaskListener listener) {
    final listening = _Listening(listener);
    _all.add(listening);
    return () {
      listening.active = false;
      _all.remove(listening);
    };
  }

  /// Those who follow each control and page now; null when nobody does, so
  /// that nobody looks for what no one wants to know.
  TaskAudience? get followers {
    final followers = [
      for (final l in _all)
        if (l.listener.followsControls) l,
    ];
    return followers.isEmpty ? null : TaskAudience._(followers);
  }

  /// Whether a listener knows of typed text that is not saved yet.
  bool get holdsUnsavedText => _all.any((l) => l.listener.holdsUnsavedText);

  /// Reports a step that is no command: a page, a choice, a field.
  void step(
    String action, {
    String? target,
    Map<String, Object?> payload = const {},
    StepValues values = StepValues.none,
  }) {
    if (_all.isEmpty) return;
    TaskAudience._(_all).step(
      action,
      target: target,
      payload: payload,
      values: values,
    );
  }

  /// Reports a command BEFORE it runs. The answer takes its result; null
  /// when nobody waits for one. The command runs regardless.
  TaskAttempt? attempt(
    String action, {
    String? target,
    Map<String, Object?> payload = const {},
    StepValues values = StepValues.none,
  }) => _all.isEmpty
      ? null
      : TaskAudience._(_all).attempt(
          action,
          target: target,
          payload: payload,
          values: values,
        );

  /// Reports a guarded action before it runs; null when nobody follows it.
  GuardedAttempt? started(String domain, String message) {
    final heard = _ask(_all, (l) => l.started(domain, message));
    return heard.isEmpty ? null : GuardedAttempt._(heard);
  }

  /// Reports a window that was opened or closed.
  void windowChanged({required bool opened}) =>
      _tell(_all, (l) => l.windowChanged(opened: opened));
}

/// The listeners of one moment. Kept until something is certain, it reaches
/// those who listened then and still do, nobody who came later.
class TaskAudience {
  const TaskAudience._(this._heard);
  final List<_Listening> _heard;

  /// Tells them of a step that is no command.
  void step(
    String action, {
    String? target,
    Map<String, Object?> payload = const {},
    StepValues values = StepValues.none,
  }) {
    final step = TaskStep(
      action,
      target: target,
      payload: payload,
      values: values,
    );
    _tell(_heard, (l) => l.step(step));
  }

  /// Tells them of a command; the answer takes its result, null when nobody
  /// waits for one.
  TaskAttempt? attempt(
    String action, {
    String? target,
    Map<String, Object?> payload = const {},
    StepValues values = StepValues.none,
  }) {
    final step = TaskStep(
      action,
      target: target,
      payload: payload,
      values: values,
    );
    final heard = _ask(_heard, (l) => l.attempt(step));
    return heard.isEmpty ? null : TaskAttempt._(heard);
  }
}

/// A command on its way. It needs no screen, so one that closed meanwhile
/// still says what came of it.
class TaskAttempt {
  const TaskAttempt._(this._heard);
  final List<_Asked> _heard;

  /// Says that the command ended with [outcome]. Only those who heard the
  /// attempt are told, and only while they still listen. Never throws.
  void resolve(String outcome, {Map<String, Object?> payload = const {}}) =>
      _answer(_heard, (l, token) => l.result(token, outcome, payload: payload));

  /// [resolve] with what a feature read from the answer or the error.
  void resolveWith(({String outcome, Map<String, Object?> payload}) o) =>
      resolve(o.outcome, payload: o.payload);
}

/// A guarded action on its way, for those who follow it.
class GuardedAttempt {
  const GuardedAttempt._(this._heard);
  final List<_Asked> _heard;

  /// Says that it is over: with [error] when it failed, [pending] when a
  /// policy held it. Never throws.
  void ended({Object? error, bool pending = false}) => _answer(
    _heard,
    (l, token) => l.ended(token, error: error, pending: pending),
  );
}

/// One listener from the moment it was added until it is removed. The same
/// listener added again is another one: it hears no result of before.
class _Listening {
  _Listening(this.listener);
  final TaskListener listener;
  bool active = true;
}

/// Who heard an attempt, and what they want to be handed with its result.
typedef _Asked = ({_Listening by, Object token});

/// Tells each of [all] that still listens. Over a copy: a listener may stop
/// listening because of what it hears.
void _tell(List<_Listening> all, void Function(TaskListener listener) tell) {
  if (all.isEmpty) return;
  for (final l in all.toList()) {
    _safely(l, () => tell(l.listener));
  }
}

/// Asks each of [all] that still listens and keeps those that answered.
List<_Asked> _ask(
  List<_Listening> all,
  Object? Function(TaskListener listener) ask,
) {
  if (all.isEmpty) return const [];
  final heard = <_Asked>[];
  for (final l in all.toList()) {
    _safely(l, () {
      final token = ask(l.listener);
      if (token != null) heard.add((by: l, token: token));
    });
  }
  return heard;
}

/// Hands each of [heard] that still listens its own token with the result.
void _answer(
  List<_Asked> heard,
  void Function(TaskListener listener, Object token) answer,
) {
  for (final (:by, :token) in heard) {
    _safely(by, () => answer(by.listener, token));
  }
}

/// Runs [hear] while [listening] is active. What it throws is a fault of the
/// listener: it is logged without its words, which may name what was typed.
void _safely(_Listening listening, void Function() hear) {
  if (!listening.active) return;
  try {
    hear();
  } on Object catch (e, st) {
    TraceLogger.instance.warn(
      'observe',
      'a listener did not hear (${e.runtimeType})',
      stackTrace: st,
    );
  }
}
