// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1867 — a guide being followed on the live app.
//
// The session holds ONE run of a reviewed guide and feeds it what really
// happens: the actions and outcomes the recorder's own capture already
// resolves (what the screens report and the generic layer of
// ui_capture.dart). They reach the session through the app's one observer
// (core/observe/), to which it listens only while a guide runs.
//
// The run is bound to the installation and account it was started in, and
// to one business: the one in which its first step on a business page was
// done. When one of them changes, or the workspace turns the task recorder
// off, the run pauses with its reason; resuming rechecks them and a command
// step that was waiting is asked again, never assumed (guide_run.dart in the package).
// Nothing here enters a value or starts a command, so whether the person may
// follow the guide is asked at the start and on resuming, not at each step:
// the server decides about every command itself.

import 'package:deskilo_task_guide_ui/guide_commands.dart';
import 'package:deskilo_task_guide_ui/guide_session_state.dart';
import 'package:deskilo_task_recording/deskilo_task_recording.dart'
    show ReplayRequest, ReplayVerdict;
import 'package:deskilo_task_recording/guide_run.dart' as core show GuideRun;
import 'package:deskilo_task_recording/task_guide.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderSubscription;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../app/route_classes.dart' show isPersonalLayer;
import '../../../core/help/help_arbiter.dart';
import '../../../core/observe/task_observer.dart';
import '../application/app_recorder.dart' show RecorderScope;
import '../domain/action_registry.dart' show RecorderActions;
import '../providers/recorder_alive.dart';
import '../providers/recorder_providers.dart';
import 'app_guides.dart';
import 'guide_replay.dart';

export 'package:deskilo_task_guide_ui/guide_session_state.dart';

part 'guide_session.g.dart';

/// Holds the running guide and feeds it what the person really does.
@Riverpod(keepAlive: true)
class GuideSession extends _$GuideSession
    with TaskListener
    implements GuideCommands {
  RecorderScope? _startScope;
  late DeskiloReplayAuthorizer _authorizer;

  /// Where each command on its way was started.
  final Map<Object, GuideReplayFacts?> _askedIn = {};

  /// The business the run belongs to, once it does.
  ({String id, String name})? _home;

  /// A step on a business page was done: the run belongs to the business that
  /// is open, as soon as that one is known.
  bool _bound = false;
  ProviderSubscription<GuideReplayFacts?>? _factsWatch;

  /// What [state] says, as it was when it was made: the run in it goes on.
  List<Object?> _said = const [];

  /// Ends the listening of the run that is going on; null while none is.
  void Function()? _stopListening;

  @override
  GuideSessionState build() {
    _authorizer = DeskiloReplayAuthorizer(() => ref.read(guideReplayFactsProvider));
    ref
      ..listen(recorderScopeProvider, (_, next) {
        if (next != _startScope) _pause(GuidePauseReason.scopeChanged);
      })
      ..listen(taskRecorderAvailableProvider, (_, on) {
        if (!on) _pause(GuidePauseReason.featureOff);
      })
      ..onDispose(_release);
    return const GuideSessionState();
  }

  /// Starts [guide] in the current scope. A guide that is not runnable
  /// (unknown actions, a newer contract) is refused by the caller's
  /// decoder before it gets here; a signed-out person cannot start one.
  bool start(TaskGuide guide) {
    final linked = linkedGuide(guide);
    if (linked == null) return false;
    final scope = ref.read(recorderScopeProvider);
    if (scope == null ||
        !ref.read(taskRecorderAvailableProvider) ||
        !_mayFollow(linked)) {
      return false;
    }
    _release();
    _startScope = scope;
    _home = null;
    _bound = false;
    // Only while a guide runs: nothing else needs these facts kept warm.
    _factsWatch = ref.listen(
      guideReplayFactsProvider,
      (_, _) => _checkBusiness(),
    );
    _stopListening = taskObserver.listen(this);
    _set(GuideRun(linked), pauseReason: null);
    // The guide is followed and shown by the live layer.
    ref.read(recorderOpenedProvider.notifier).open();
    return true;
  }

  /// Whether the person may do the commands of [guide] as far as is known
  /// now. Asked at the start and on resuming only.
  bool _mayFollow(TaskGuide guide) {
    final scope = _authorizer.currentScope();
    if (scope == null) return true;
    return guide.steps
        .where((s) => s.isCommand)
        .every(
          (s) =>
              _authorizer
                  .authorizeNow(
                    ReplayRequest(action: s.action!, target: s.target),
                    scope,
                  )
                  .verdict ==
              ReplayVerdict.allowed,
        );
  }

  // ── what really happened ──────────────────────────────────────────────

  /// A guide points at controls and pages, so it follows each of them.
  @override
  bool get followsControls => true;

  @override
  void step(TaskStep step) => action(step.action, target: step.target);

  /// Every command is answered with a token, also one that no step waits for:
  /// its result is a moment to look at which business is open.
  @override
  Object? attempt(TaskStep step) => (asked: action(step.action, target: step.target));

  @override
  void result(
    Object token,
    String outcome, {
    Map<String, Object?> payload = const {},
  }) {
    if (token case (asked: final Object? asked)) {
      this.outcome(outcome, token: asked);
    }
  }

  /// The person did [actionId]; the answer is the token of a command that a
  /// step of the guide waits for.
  Object? action(String actionId, {String? target}) {
    _checkBusiness();
    Object? token;
    _change((run) {
      token = run.onAction(actionId, target: target);
      if (token != null) _askedIn[token!] = ref.read(guideReplayFactsProvider);
    });
    return token;
  }

  /// The command of [token] ended with [outcomeId].
  void outcome(String outcomeId, {required Object? token}) {
    _checkBusiness();
    _change((run) {
      if (token == null || !_askedIn.containsKey(token)) return;
      final asked = _askedIn.remove(token);
      if (_isElsewhere(asked, ref.read(guideReplayFactsProvider))) {
        // Asked in one business, answered in another: the answer belongs to
        // the first and completes nothing in the second. The step asks
        // again, never assumed.
        run.abandonAttempt();
        return;
      }
      run.onOutcome(outcomeId, token: token);
    });
  }

  /// Whether [now] is known to be another account or business than [asked].
  bool _isElsewhere(GuideReplayFacts? asked, GuideReplayFacts? now) {
    if (asked == null) return false;
    if (now == null || asked.accountDigest != now.accountDigest) return true;
    final (from, to) = (asked.workspaceId, now.workspaceId);
    return from != null && to != null && from != to;
  }

  // ── one business ──────────────────────────────────────────────────────

  /// Ties the run to the open business after its first step on a business
  /// page, pauses it in another one, and notices the way back.
  void _checkBusiness() {
    final run = state.run;
    if (run == null || !_bound) return;
    final facts = ref.read(guideReplayFactsProvider);
    final open = facts?.workspaceId;
    // Unknown while it is loading: that is not another business.
    if (open == null) return;
    final name = facts?.workspaceName ?? '';
    final home = _home ??= (id: open, name: name);
    final elsewhere = open == home.id ? null : name;
    if (elsewhere != null && run.state == GuideRunState.running) {
      run.pause();
      _set(
        run,
        pauseReason: GuidePauseReason.businessChanged,
        elsewhere: elsewhere,
      );
    } else if (state.pauseReason == GuidePauseReason.businessChanged &&
        elsewhere != state.elsewhere) {
      _set(run, pauseReason: state.pauseReason, elsewhere: elsewhere);
    }
  }

  /// After the person did a step: the first one on a business page decides
  /// which business the run belongs to.
  void _bindBusiness(core.GuideRun run) {
    final page = run.lastTouched?.destination;
    if (_bound || page == null || isPersonalLayer(Uri.parse(page).path)) return;
    _bound = true;
    _checkBusiness();
  }

  // ── what the person chose ─────────────────────────────────────────────

  /// The person read or did the current step, which nobody can observe.
  @override
  void acknowledge() => _change((run) => run.acknowledge());

  /// The person goes on without the current step.
  @override
  void skip() => _change((run) => run.skip());

  /// The person goes to the step before; nothing they did is undone.
  @override
  void back() => _change((run) => run.back());

  /// The person goes to the step [id].
  @override
  void visit(String id) => _change((run) => run.visit(id));

  /// Resumes only where it paused: the same scope, the feature on.
  @override
  bool resume() {
    final run = state.run;
    if (run == null || run.state != GuideRunState.paused) return false;
    _checkBusiness();
    if (ref.read(recorderScopeProvider) != _startScope ||
        !ref.read(taskRecorderAvailableProvider) ||
        !state.canResume ||
        !_mayFollow(run.guide)) {
      return false;
    }
    run.resume();
    _set(run, pauseReason: null);
    return true;
  }

  /// The person ends the guide before its last step.
  @override
  void stop() {
    final run = state.run;
    if (run == null) return;
    run.stop();
    _release();
    _set(run, pauseReason: state.pauseReason);
  }

  /// Closes a finished or stopped guide.
  @override
  void close() {
    _release();
    if (state.run == null) return;
    _said = const [];
    state = GuideSessionState(revision: state.revision + 1);
    _tellArbiter();
  }

  /// [page] is open because the person asked for the page of [step]: a step
  /// that waits for just that has happened, on the page it names only.
  @override
  void opened(GuideStep step, {required String page}) {
    final path = Uri.parse(page).path;
    if (step.action == RecorderActions.uiOpenScreen && path == step.target) {
      action(RecorderActions.uiOpenScreen, target: step.target);
    } else if (step.action == RecorderActions.openReserve &&
        path == '/reserve') {
      action(RecorderActions.openReserve);
    }
  }

  /// Pauses a guide that runs, for [reason].
  void _pause(GuidePauseReason reason) {
    final run = state.run;
    if (run == null || run.state != GuideRunState.running) return;
    run.pause();
    _set(run, pauseReason: reason);
  }

  /// Does [apply] to the run and tells what came of it.
  void _change(void Function(core.GuideRun run) apply) {
    final run = state.run;
    if (run == null) return;
    apply(run);
    if (run.state == GuideRunState.running) _bindBusiness(run);
    if (run.state == GuideRunState.completed) _release();
    _set(run, pauseReason: state.pauseReason, elsewhere: state.elsewhere);
  }

  /// Tells everybody who watches where [run] is now and why it is paused. Most
  /// of what a person does is no part of the guide: that makes no new state,
  /// so nothing is built for it.
  void _set(
    core.GuideRun run, {
    required GuidePauseReason? pauseReason,
    String? elsewhere,
  }) {
    final paused = run.state == GuideRunState.paused;
    final next = GuideSessionState(
      run: run,
      pauseReason: paused ? pauseReason : null,
      revision: state.revision + 1,
      business: _home?.name,
      elsewhere: paused ? elsewhere : null,
    );
    final said = [
      ..._standOf(run),
      next.pauseReason,
      next.business,
      next.elsewhere,
    ];
    if (listEquals(said, _said)) return;
    _said = said;
    state = next;
    _tellArbiter();
  }

  /// All that is shown of [run], to compare it with what it was before.
  List<Object?> _standOf(core.GuideRun run) => [
    run,
    run.state,
    run.current?.id,
    run.uncertain,
    for (final step in run.guide.steps) ...[
      run.statusOf(step.id),
      for (final advice in step.recovery) run.statusOf(advice.id),
    ],
  ];

  /// The help surface's one arbiter: an open guide outranks tips.
  void _tellArbiter() =>
      ref.read(helpArbiterProvider.notifier).guide(active: state.run != null);

  /// Stops listening: no guide runs any more, or another one starts.
  void _release() {
    _askedIn.clear();
    _factsWatch?.close();
    _factsWatch = null;
    _stopListening?.call();
    _stopListening = null;
  }
}
