// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1867 — following a guide: a pure state machine fed by what really
// happens on the forms.
//
// It advances on actual events only. Doing the registered action of a
// plain step completes it; doing a command's action only ATTEMPTS it —
// the step waits for the command's real outcome, and only an expected
// outcome completes it. A refusal shows the step's advice while the command
// goes on being heard; a lost answer leaves the step uncertain, asking the
// person to check before trying again. Instructions and manual steps are
// acknowledged, never "verified". Skipping marks a step skipped, never
// done. Back, stop and pause never undo or repeat a command, and nothing
// here enters a value or starts anything: the runner only listens.
//
// People do not follow a list line by line, so the run hears the current
// step and those after it, up to and including the next one that is not
// optional. What nobody saw on the way there is "passed", never "done".

import 'action_catalogue.dart';
import 'task_guide.dart';

/// What is known of one step. `passed`: the person went on to a later step
/// and nobody saw this one happen.
enum GuideStepStatus { pending, waiting, done, acknowledged, skipped, passed }

enum GuideRunState { running, paused, completed, stopped }

/// One person following one guide.
class GuideRun {
  GuideRun(this.guide, {required this.registry})
    : _status = {
        for (final s in guide.steps) ...{
          s.id: GuideStepStatus.pending,
          for (final r in s.recovery) r.id: GuideStepStatus.pending,
        },
      };

  final TaskGuide guide;
  final ActionRegistry registry;
  final Map<String, GuideStepStatus> _status;

  int _index = 0;
  int? _recoveryIndex;
  GuideRunState _state = GuideRunState.running;
  bool _uncertain = false;
  GuideStep? _lastTouched;

  /// The commands of this guide that were started and not yet answered.
  final Map<Object, GuideStep> _attempts = {};

  GuideRunState get state => _state;

  /// The last command's answer never came: the person should check
  /// whether it happened before trying again.
  bool get uncertain => _uncertain;

  /// The step the person last did, tried or acknowledged themselves.
  GuideStep? get lastTouched => _lastTouched;

  /// How many steps that are not optional nobody saw happen.
  int get leftOut => guide.steps
      .where(
        (s) =>
            !s.optional &&
            (statusOf(s.id) == GuideStepStatus.skipped ||
                statusOf(s.id) == GuideStepStatus.passed),
      )
      .length;

  GuideStepStatus statusOf(String stepId) =>
      _status[stepId] ?? GuideStepStatus.pending;

  GuideStep? get _main =>
      _index < guide.steps.length ? guide.steps[_index] : null;

  /// The step the person is on: a recovery step while recovering.
  GuideStep? get current {
    final main = _main;
    final r = _recoveryIndex;
    if (main == null || r == null) return main;
    return main.recovery[r];
  }

  bool get _live => _state == GuideRunState.running;

  /// Whether the action and target of [step] say WHICH thing was done. A tap on
  /// a control without a listed name, or a generic step without a target,
  /// happens in many places: such a step is heard while it is the current one,
  /// and never carries the run ahead.
  bool _identifies(GuideStep step) => step.target == null
      ? registry.action(step.action)?.generic == null
      : step.target != registry.unnamedControl;

  /// The person did [actionId] on a form — on [target] when the recorder
  /// could name the control. A step that names its control completes only
  /// on that control: the same kind of tap elsewhere is not this step.
  /// Returns a token when a command of the guide was started; its answer is
  /// told with that token.
  Object? onAction(String actionId, {String? target}) {
    final step = _heard(actionId, target);
    if (step != null) {
      _lastTouched = step;
      _goTo(step);
      if (!step.isCommand) {
        _complete(step, GuideStepStatus.done);
        return null;
      }
      // A tap is not a booking: wait for what the command answers.
      if (!_finished(step)) _status[step.id] = GuideStepStatus.waiting;
      _uncertain = false;
      return _begin(step);
    }
    final elsewhere = _heardOutOfOrder(actionId, target);
    if (elsewhere == null) return null;
    _lastTouched = elsewhere;
    if (elsewhere.isCommand) return _begin(elsewhere);
    _status[elsewhere.id] = GuideStepStatus.done;
    return null;
  }

  Object _begin(GuideStep command) {
    final token = Object();
    _attempts[token] = command;
    return token;
  }

  bool _finished(GuideStep step) => switch (statusOf(step.id)) {
    GuideStepStatus.done || GuideStepStatus.acknowledged => true,
    _ => false,
  };

  bool _waiting(GuideStep step) =>
      statusOf(step.id) == GuideStepStatus.waiting;

  /// Whether [actionId] on [target] is what [step] waits for.
  bool _matches(GuideStep step, String actionId, String? target) =>
      step.kind == GuideStepKind.perform &&
      step.action == actionId &&
      (step.target == null || step.target == target);

  /// The first of [steps] from [from] on that [actionId] fulfils, looking no
  /// further than the next step that is neither optional nor finished.
  GuideStep? _firstHeard(
    List<GuideStep> steps,
    int from,
    String actionId,
    String? target,
  ) {
    for (var i = from; i < steps.length; i++) {
      final step = steps[i];
      final ahead = i > from;
      if (ahead && _finished(step)) continue;
      if (_matches(step, actionId, target) &&
          !_waiting(step) &&
          (!ahead || _identifies(step))) {
        return step;
      }
      if (ahead && !step.optional) break;
    }
    return null;
  }

  /// The step that [actionId] on [target] fulfils where the person is now:
  /// of the advice being shown, or else of the guide itself.
  GuideStep? _heard(String actionId, String? target) {
    final main = _main;
    if (!_live || main == null) return null;
    final advice = _recoveryIndex;
    if (advice == null) {
      return _firstHeard(guide.steps, _index, actionId, target);
    }
    // While advice is shown, the command it belongs to is still heard: who
    // corrects the form and presses again must not be asked a second time.
    return _firstHeard(main.recovery, advice, actionId, target) ??
        (_matches(main, actionId, target) ? main : null);
  }

  /// A step away from where the person is that [actionId] still settles: one
  /// that was passed and is done after all, or a command of the guide.
  GuideStep? _heardOutOfOrder(String actionId, String? target) {
    if (!_live) return null;
    final same = guide.steps
        .where((s) => _matches(s, actionId, target) && _identifies(s))
        .toList();
    for (final step in same) {
      if (statusOf(step.id) == GuideStepStatus.passed) return step;
    }
    // The same command twice in a guide: doing the finished one once more is
    // a correction of it, not the later one.
    if (same.any(_finished)) return null;
    for (final step in same) {
      if (step.isCommand && !_waiting(step)) return step;
    }
    return null;
  }

  /// Whether [actionId] on [target] would start an attempt of a COMMAND now.
  bool wouldAttemptCommand(String actionId, {String? target}) =>
      _heard(actionId, target)?.isCommand ?? false;

  int _indexOf(GuideStep main) =>
      guide.steps.indexWhere((s) => s.id == main.id);

  /// Puts the run on [step], which was just heard; what was not seen on the
  /// way there is passed.
  void _goTo(GuideStep step) {
    final advice = _recoveryIndex;
    if (advice != null) {
      final recovery = _main!.recovery;
      final at = recovery.indexWhere((s) => s.id == step.id);
      if (at >= 0) {
        _passOver(recovery, advice, at);
        _recoveryIndex = at;
        return;
      }
      _recoveryIndex = null;
    }
    final at = _indexOf(step);
    _passOver(guide.steps, _index, at);
    _index = at;
  }

  void _passOver(List<GuideStep> steps, int from, int to) {
    for (var i = from; i < to; i++) {
      if (_status[steps[i].id] == GuideStepStatus.pending) {
        _status[steps[i].id] = GuideStepStatus.passed;
      }
    }
  }

  /// The command started with [token] answered [outcomeId]. A confirmed
  /// answer completes its step wherever the person is by now.
  void onOutcome(String outcomeId, {required Object? token}) {
    if (!_live) return;
    final step = _attempts.remove(token);
    if (step == null) return;
    final at = _indexOf(step);
    final here = at == _index && _recoveryIndex == null;
    if (step.expectedOutcomes.contains(outcomeId)) {
      if (at == _index) {
        _recoveryIndex = null;
        _complete(step, GuideStepStatus.done);
      } else {
        _status[step.id] = GuideStepStatus.done;
      }
      return;
    }
    final asked = _waiting(step);
    if (asked) _status[step.id] = GuideStepStatus.pending;
    // An attempt out of order that failed says nothing about the guide.
    if (!asked && !here) return;
    _index = at;
    _recoveryIndex = null;
    final state = registry.outcome(outcomeId)?.state;
    if (state == ObservationState.refused && step.recovery.isNotEmpty) {
      _recoveryIndex = 0;
    } else if (state == ObservationState.outcomeUnknown) {
      _uncertain = true;
    }
  }

  /// The person read an instruction or did a manual step.
  void acknowledge() {
    final step = current;
    if (!_live || step == null) return;
    if (step.kind == GuideStepKind.perform) return;
    _lastTouched = step;
    _complete(step, GuideStepStatus.acknowledged);
  }

  /// The person chose to go on without this step. Skipped is never done, and
  /// a step that is finished stays finished.
  void skip() {
    final step = current;
    if (!_live || step == null) return;
    if (_status[step.id] == GuideStepStatus.waiting) return;
    _complete(step, GuideStepStatus.skipped);
  }

  /// Shows the previous main step again. Nothing is undone or repeated, and a
  /// command still on its way is still heard when it answers.
  void back() {
    if (!_live) return;
    if (_recoveryIndex != null) {
      _recoveryIndex = null;
      return;
    }
    if (_index > 0) _index--;
  }

  /// Inspect or revisit any step without marking intervening steps complete
  /// and without abandoning an in-flight command.
  void visit(String id) {
    if (!_live ||
        current != null && statusOf(current!.id) == GuideStepStatus.waiting) {
      return;
    }
    final index = guide.steps.indexWhere((s) => s.id == id);
    if (index < 0) return;
    _index = index;
    _recoveryIndex = null;
  }

  /// The account, workspace or feature changed under the guide. A command
  /// that was waiting is not assumed to have happened: the step asks again.
  void pause() {
    if (_state != GuideRunState.running) return;
    abandonAttempt();
    _state = GuideRunState.paused;
  }

  /// Resumes after a pause.
  void resume() {
    if (_state == GuideRunState.paused) _state = GuideRunState.running;
  }

  /// The commands on their way can no longer be tied to the scope they were
  /// asked in (the account or workspace changed): their answers, if they ever
  /// come, complete nothing. A step that waited asks again.
  void abandonAttempt() {
    for (final step in _attempts.values) {
      if (!_waiting(step)) continue;
      _status[step.id] = GuideStepStatus.pending;
      _uncertain = true;
    }
    _attempts.clear();
  }

  /// Ends the run where it is.
  void stop() {
    abandonAttempt();
    if (_state != GuideRunState.completed) _state = GuideRunState.stopped;
  }

  /// Settles the step the person is on and shows the next open one.
  void _complete(GuideStep step, GuideStepStatus status) {
    if (!_finished(step)) _status[step.id] = status;
    _uncertain = false;
    final r = _recoveryIndex;
    if (r != null) {
      // Advice followed to its end: back to the command, to try again.
      _recoveryIndex = r + 1 < _main!.recovery.length ? r + 1 : null;
      return;
    }
    _index++;
    while (_index < guide.steps.length && !_open(guide.steps[_index])) {
      _index++;
    }
    if (_index < guide.steps.length) return;
    final remaining = guide.steps.indexWhere(_open);
    if (remaining >= 0) {
      _index = remaining;
    } else {
      _state = GuideRunState.completed;
    }
  }

  /// Whether [step] still asks for something: to be done, or an answer.
  bool _open(GuideStep step) =>
      statusOf(step.id) == GuideStepStatus.pending || _waiting(step);
}
