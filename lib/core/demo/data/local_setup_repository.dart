// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import '../../../features/workspace/domain/local_setup.dart';
import '../../../features/workspace/domain/setup_journey.dart';
import '../../../features/workspace/domain/setup_levels.dart';
import '../../../features/workspace/domain/setup_status.dart';
import '../../../features/workspace/domain/setup_step_draft.dart';
import '../../../features/workspace/domain/setup_step_timing.dart';
import '../../../features/workspace/domain/workspace_readiness.dart';
import '../demo_names.dart';
import 'fake_workspace_templates.dart' show demoConfiguration;
import 'fixture_clock.dart';

/// #1656 — local needs for tests and Demo (where nothing is missing).
class FakeLocalSetupRepository implements LocalSetupRepository {
  FakeLocalSetupRepository({
    this.needs = const {},
    this.missing = const [],
    this.readinessSections = const [],
    this.status = const SetupStatus(),
  });
  final Map<String, List<LocalSlot>> needs;
  List<LocalSlot> missing;

  /// #1636 — what [sections] answers; empty in Demo (nothing to report).
  List<ReadinessSection> readinessSections;

  /// #2869 — what [setupStatus] answers.
  SetupStatus status;

  /// The language whoever looks reads the app in.
  String Function() readerLanguage = () => DemoNames.language;

  /// 0545 — every step call, as `ack:<step>` or `clear:<step>`.
  final List<String> stepCalls = [];

  /// #2869 — the drafts by `<workspace>/<step>`, as the server keeps them:
  /// a discarded one stays without answers and keeps its version counting.
  final Map<String, _DraftRow> _drafts = {};

  /// #2869 — every save's request id, in order.
  final List<String> draftSaveRequests = [];

  /// #2869 — the next saves that fail: each one is stored first when
  /// [draftAnswerLost] (the answer was lost on the way back), else not.
  int failDraftSaves = 0;
  bool draftAnswerLost = false;

  /// #3282 — while set, a draft read waits for it: a test types before the
  /// stored draft arrives.
  Completer<void>? holdDraftReads;

  /// #3282 — the next draft reads that fail.
  int failDraftReads = 0;

  @override
  Future<SetupStepDraft?> stepDraft(String workspaceId, String step) async {
    await holdDraftReads?.future;
    if (failDraftReads > 0) {
      failDraftReads--;
      throw StateError('the draft read failed');
    }
    final row = _drafts['$workspaceId/$step'];
    final payload = row?.payload;
    if (row == null || payload == null) return null;
    return SetupStepDraft(
      payload: {...payload},
      version: row.version,
      updatedAt: row.updatedAt,
    );
  }

  @override
  Future<SetupDraftWrite> saveStepDraft(
    String workspaceId,
    String step, {
    required Map<String, Object?> payload,
    required int? expectedVersion,
    required String requestId,
  }) async {
    draftSaveRequests.add(requestId);
    final failing = failDraftSaves > 0;
    if (failing) failDraftSaves--;
    if (failing && !draftAnswerLost) throw StateError('offline');
    final saved = _storeDraft(
      '$workspaceId/$step',
      payload,
      expectedVersion: expectedVersion,
      requestId: requestId,
    );
    if (failing) throw StateError('the answer was lost');
    return saved;
  }

  /// Like save_setup_step_draft: idempotent per request, refused when the
  /// stored version is not the one the write was made against.
  SetupDraftWrite _storeDraft(
    String key,
    Map<String, Object?> payload, {
    required int? expectedVersion,
    required String requestId,
  }) {
    final row = _drafts[key];
    if (row != null && row.lastRequestId == requestId) {
      return SetupDraftWrite(version: row.version, updatedAt: row.updatedAt);
    }
    final live = row?.payload == null ? null : row!.version;
    if (live != expectedVersion) {
      throw SetupDraftConflict(
        '${SetupDraftConflict.messagePrefix} $key is at version $live',
      );
    }
    final next = _DraftRow(
      payload: {...payload},
      version: (row?.version ?? 0) + 1,
      updatedAt: kTestNow,
      lastRequestId: requestId,
    );
    _drafts[key] = next;
    return SetupDraftWrite(version: next.version, updatedAt: next.updatedAt);
  }

  @override
  Future<bool> discardStepDraft(
    String workspaceId,
    String step, {
    required int? expectedVersion,
  }) async {
    final key = '$workspaceId/$step';
    final row = _drafts[key];
    if (row == null || row.payload == null) return false;
    if (row.version != expectedVersion) {
      throw SetupDraftConflict(
        '${SetupDraftConflict.messagePrefix} $key is at version ${row.version}',
      );
    }
    _drafts[key] = _DraftRow(
      payload: null,
      version: row.version + 1,
      updatedAt: kTestNow,
    );
    return true;
  }

  /// #2868 — the journeys by workspace, and each save's request id.
  final Map<String, (SetupJourney, String)> _journeys = {};

  /// #3703 -- the Demo's journeys: [earlier]'s was saved before answers said where they came from (each reads as
  /// earlier); [head]'s owner confirmed that the business issues invoices, and that it takes payments online is assumed
  /// from what it already does. Each journey's levels are the ones its answers recommend.
  void seedDemoJourneys({required String earlier, required String head}) {
    SetupJourney journey(SetupAnswers answers, SetupProvenance provenance) => SetupJourney(
      answers: answers,
      levels: {for (final MapEntry(:key, :value) in recommendSetupLevels(answers).entries) key: value.level},
      version: 1,
      provenance: provenance,
    );
    _journeys[earlier] = (
      journey(const SetupAnswers({'issue_invoices', 'members_owe_money'}), const SetupProvenance()),
      'demo-journey-earlier',
    );
    _journeys[head] = (
      journey(
        const SetupAnswers({'issue_invoices', 'pay_online'}),
        const SetupProvenance(
          answerSources: {'issue_invoices': SetupAnswerSource.owner, 'pay_online': SetupAnswerSource.inferred},
          catalogueVersion: setupCatalogueVersion,
        ),
      ),
      'demo-journey-head',
    );
  }

  @override
  Future<SetupJourney?> setupJourney(String workspaceId) async =>
      _journeys[workspaceId]?.$1;

  /// Like save_setup_journey: idempotent per request, refused when the
  /// stored version is not the one the write was made against.
  /// #3713 -- the Demo keeps the two writes (features, then journey): it answers as a server from before 1175.
  @override
  Future<SetupLevelsApplied> applySetupLevelsWhole(String workspaceId, SetupLevelsRequest request) async =>
      const SetupLevelsApplied(SetupLevelsOutcome.unsupported);

  @override
  Future<int> saveSetupJourney(
    String workspaceId, {
    required SetupAnswers answers,
    required SetupLevelVector levels,
    required int? expectedVersion,
    required String requestId,
    SetupProvenance? provenance,
  }) async {
    final stored = _journeys[workspaceId];
    if (stored != null && stored.$2 == requestId) return stored.$1.version;
    if (stored?.$1.version != expectedVersion) {
      throw SetupJourneyConflict(
        '${SetupJourneyConflict.messagePrefix} $workspaceId is at version '
        '${stored?.$1.version}',
      );
    }
    final next = SetupJourney(
      answers: answers,
      levels: {...levels},
      version: (stored?.$1.version ?? 0) + 1,
      // #3703 -- as save_setup_journey: named sources are stored; none named keeps the stored ones
      provenance: provenance ?? stored?.$1.provenance ?? const SetupProvenance(),
    );
    _journeys[workspaceId] = (next, requestId);
    return next.version;
  }

  @override
  Future<void> acknowledgeStep(String workspaceId, String step) async {
    stepCalls.add('ack:$step');
    // a yes to the usual values settles the step, as setup_step_acknowledge does
    final usual = status.steps.any((s) => s.step == step && s.value == SetupStepValue.usual);
    if (usual) _kept.add(step);
    _markStep(
      step,
      (s) => usual || s.manual ? SetupStepState.ready : SetupStepState.deferred,
      value: usual ? SetupStepValue.set : null,
    );
  }

  @override
  Future<void> clearStepAcknowledgement(String workspaceId, String step) async {
    stepCalls.add('clear:$step');
    final wasKept = _kept.remove(step);
    _markStep(
      step,
      (_) => wasKept ? SetupStepState.ready : SetupStepState.needsConfiguration,
      value: wasKept ? SetupStepValue.usual : null,
    );
  }

  /// The steps whose usual values were kept, which Undo takes back.
  final Set<String> _kept = {};

  /// Like the server: the step's state follows the acknowledgement, and so does
  /// its [value]; a status that names values calls a step marked done set.
  void _markStep(String step, SetupStepState Function(SetupStepStatus) state, {SetupStepValue? value}) {
    SetupStepValue? valueOf(SetupStepStatus s) => switch ((value, s.value)) {
      (final v?, _) => v,
      (_, null) => null,
      _ => state(s) == SetupStepState.ready ? SetupStepValue.set : SetupStepValue.missing,
    };
    final before = status;
    status = SetupStatus(
      milestones: before.milestones,
      steps: [
        for (final s in before.steps)
          if (s.step == step)
            SetupStepStatus(
              step: s.step,
              milestone: s.milestone,
              required: s.required,
              state: state(s),
              value: valueOf(s),
              route: s.route,
              blockedBy: s.blockedBy,
              manual: s.manual,
            )
          else
            s,
      ],
    );
    // the goal's steps are the guide's steps: they change with them
    status = SetupStatus(
      steps: status.steps,
      milestones: before.milestones,
      goalChoices: before.goalChoices,
      firstGoal: before.firstGoal?.withStepsOf(status.steps),
    );
  }

  /// What each business wants to have done first, as the setting holds it:
  /// the code of a goal, or 'none'.
  final Map<String, String> firstGoals = {};

  @override
  Future<void> chooseFirstGoal(String workspaceId, SetupGoal? goal) async =>
      firstGoals[workspaceId] = goal?.code ?? 'none';

  /// How often [setupStatus] was asked.
  int statusReads = 0;

  @override
  Future<SetupStatus> setupStatus(String workspaceId) async {
    statusReads++;
    return status;
  }

  /// 9999 — every session reported, in order; like the server, the same
  /// session (workspace, step, opened at) is kept once.
  final List<SetupStepObservation> recordedTimings = [];

  @override
  Future<void> recordStepTiming(SetupStepObservation observation) async {
    final seen = recordedTimings.any(
      (o) =>
          o.workspaceId == observation.workspaceId &&
          o.step == observation.step &&
          o.openedAt == observation.openedAt,
    );
    if (!seen) recordedTimings.add(observation);
  }

  @override
  Future<List<LocalSlot>> templateNeeds(String templateId) async =>
      needs[templateId] ?? _readyNeeds(templateId, readerLanguage());

  @override
  Future<List<LocalSlot>> readiness(String workspaceId) async => missing;

  @override
  Future<List<ReadinessSection>> sections(String workspaceId) async =>
      readinessSections;

  /// The Demo's businesses issue from their own country only: the list is there, and empty.
  @override
  Future<ForeignSiteInvoicePage?> foreignSiteInvoices(String workspaceId, {String? before}) async =>
      const ForeignSiteInvoicePage();

  /// 0307 — every call, as `ack:<section>` or `clear:<section>`.
  final List<String> acknowledgementCalls = [];

  @override
  Future<void> acknowledgeSection(String workspaceId, String section) async {
    acknowledgementCalls.add('ack:$section');
    _mark(section, acknowledged: true);
  }

  @override
  Future<void> clearAcknowledgement(String workspaceId, String section) async {
    acknowledgementCalls.add('clear:$section');
    _mark(section, acknowledged: false);
  }

  void _mark(String section, {required bool acknowledged}) {
    readinessSections = [
      for (final s in readinessSections)
        if (readinessSectionCode(s.area) == section)
          ReadinessSection(
            area: s.area,
            state: s.state,
            required: s.required,
            route: s.route,
            actor: s.actor,
            reason: s.reason,
            recordedAt: s.recordedAt,
            acknowledged: acknowledged,
          )
        else
          s,
    ];
  }
}

/// #2869 — one stored draft of [FakeLocalSetupRepository].
class _DraftRow {
  const _DraftRow({
    required this.payload,
    required this.version,
    required this.updatedAt,
    this.lastRequestId,
  });

  /// Null once discarded.
  final Map<String, Object?>? payload;
  final int version;
  final DateTime updatedAt;
  final String? lastRequestId;
}

/// What the configuration [templateId] of the Demo leaves to the business: who gives its classes and appointments, and
/// the prices it does not state, by their names in [language]. Empty for any other.
List<LocalSlot> _readyNeeds(String templateId, String language) {
  final ready = demoConfiguration(templateId, language);
  if (ready == null) return const [];
  final tables = ready.tables;
  List<String> names(String table, bool Function(Map<String, Object?> row) which) => [
    for (final row in tables[table] ?? const <Map<String, Object?>>[])
      if (which(row)) '${row['name']}',
  ]..sort();
  final given = names('services', (row) => row['offered_as'] != null);
  return [
    if (given.isNotEmpty)
      LocalSlot(kind: LocalSlotKind.classTeacher, required: true, route: '/sessions/timetable', names: given),
    for (final (table, price, route) in const [
      ('services', 'price_cents', '/services'),
      ('session_entitlement_products', 'price_minor', '/sessions/products'),
    ])
      if (names(table, (row) => row[price] == null) case final open when open.isNotEmpty)
        LocalSlot(kind: LocalSlotKind.prices, required: true, route: route, names: open),
  ];
}
