// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/backend/schema_version.dart' show isMissingFunction;
import '../../../core/codes/dk_code.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/local_setup.dart';
import '../domain/setup_journey.dart';
import '../domain/setup_levels.dart';
import '../domain/setup_status.dart';
import '../domain/setup_step_draft.dart';
import '../domain/setup_step_timing.dart';
import '../domain/workspace_readiness.dart';

/// #1656 — template_local_needs and workspace_local_readiness (0280).
class SupabaseLocalSetupRepository implements LocalSetupRepository {
  const SupabaseLocalSetupRepository(this._client);
  final SupabaseClient _client;

  @override
  Future<List<LocalSlot>> templateNeeds(String templateId) async =>
      LocalSlot.listFromJson(
        await _client.rpc<Object?>(
          'template_local_needs',
          params: {'p_template_id': templateId},
        ),
      );

  @override
  Future<List<LocalSlot>> readiness(String workspaceId) async =>
      LocalSlot.listFromJson(
        await _client.rpc<Object?>(
          'workspace_local_readiness',
          params: {'p_workspace_id': workspaceId},
        ),
      );

  @override
  Future<SetupStatus> setupStatus(String workspaceId) async =>
      SetupStatus.fromJson(
        await _client.rpc<Object?>(
          'workspace_setup_status',
          params: {'p_workspace_id': workspaceId},
        ),
      );

  @override
  Future<void> chooseFirstGoal(String workspaceId, SetupGoal? goal) async {
    try {
      await _client.rpc<Object?>(
        'setup_goal_choose_v1',
        params: {'p_workspace': workspaceId, 'p_goal': goal?.code ?? 'none'},
      );
    } on Object catch (e, st) {
      final failure = appFailureFrom(e);
      final off = failure is Refusal && failure.code == DkCode.dkx11;
      Error.throwWithStackTrace(off ? const SetupGoalOff() : failure, st);
    }
  }

  @override
  Future<List<ReadinessSection>> sections(String workspaceId) async =>
      ReadinessSection.listFromJson(
        await _client.rpc<Object?>(
          'workspace_readiness',
          params: {'p_workspace_id': workspaceId},
        ),
      );

  @override
  Future<ForeignSiteInvoicePage?> foreignSiteInvoices(String workspaceId, {String? before}) async {
    try {
      return ForeignSiteInvoicePage.fromJson(
        await _client.rpc<Object?>(
          'invoices_from_foreign_sites_v1',
          params: {'p_workspace_id': workspaceId, 'p_before': ?before},
        ),
      );
    } on Object catch (e, st) {
      // A server before this list, or a reader without the right: the notice stands without its button.
      if (e is! PostgrestException || !(isMissingFunction(e) || e.code == DkCode.dkn01)) rethrow;
      TraceLogger.instance.log(TraceLevel.debug, 'workspace', 'invoices_from_foreign_sites_v1: no list here', error: e, stackTrace: st);
      return null;
    }
  }

  @override
  Future<void> acknowledgeSection(String workspaceId, String section) =>
      _client.rpc<Object?>(
        'acknowledge_readiness_section',
        params: {'p_workspace_id': workspaceId, 'p_section': section},
      );

  @override
  Future<void> clearAcknowledgement(String workspaceId, String section) =>
      _client.rpc<Object?>(
        'clear_readiness_acknowledgement',
        params: {'p_workspace_id': workspaceId, 'p_section': section},
      );

  @override
  Future<void> acknowledgeStep(String workspaceId, String step) =>
      _client.rpc<Object?>(
        'acknowledge_setup_step',
        params: {'p_workspace_id': workspaceId, 'p_step': step},
      );

  @override
  Future<void> clearStepAcknowledgement(String workspaceId, String step) =>
      _client.rpc<Object?>(
        'clear_setup_step_acknowledgement',
        params: {'p_workspace_id': workspaceId, 'p_step': step},
      );

  @override
  Future<SetupStepDraft?> stepDraft(String workspaceId, String step) async =>
      SetupStepDraft.fromJson(
        await _client.rpc<Object?>(
          'get_setup_step_draft',
          params: {'p_workspace_id': workspaceId, 'p_step': step},
        ),
      );

  @override
  Future<SetupDraftWrite> saveStepDraft(
    String workspaceId,
    String step, {
    required Map<String, Object?> payload,
    required int? expectedVersion,
    required String requestId,
  }) async => SetupDraftWrite.fromJson(
    await _drafts('save_setup_step_draft', {
      'p_workspace_id': workspaceId,
      'p_step': step,
      'p_payload': payload,
      'p_expected_version': expectedVersion,
      'p_request_id': requestId,
    }),
  );

  @override
  Future<bool> discardStepDraft(
    String workspaceId,
    String step, {
    required int? expectedVersion,
  }) async =>
      await _drafts('discard_setup_step_draft', {
        'p_workspace_id': workspaceId,
        'p_step': step,
        'p_expected_version': expectedVersion,
      }) ==
      true;

  @override
  Future<SetupJourney?> setupJourney(String workspaceId) async =>
      SetupJourney.fromJson(
        await _client.rpc<Object?>(
          'get_setup_journey',
          params: {'p_workspace_id': workspaceId},
        ),
      );

  @override
  Future<SetupLevelsApplied> applySetupLevelsWhole(String workspaceId, SetupLevelsRequest request) async {
    final (:flags, :expected, :answers, :levels, :expectedVersion, :requestId, :provenance) = request;
    try {
      final answer = await _client.rpc<Object?>(
        'apply_setup_levels_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_flags': flags,
          'p_expected': expected.isEmpty ? null : expected,
          'p_answers': answers.toJson(),
          'p_levels': {for (final MapEntry(:key, :value) in levels.entries) key.name: value},
          'p_expected_version': expectedVersion,
          'p_request_id': requestId,
          if (provenance != null) ...{
            'p_answer_sources': provenance.storedAnswerSources,
            'p_level_sources': provenance.storedLevelSources,
            'p_undecided': provenance.undecided.toList()..sort(),
            'p_catalogue_version': provenance.catalogueVersion ?? setupCatalogueVersion,
          },
        },
      );
      final r = JsonReader.of(answer, context: 'apply_setup_levels_v1');
      return SetupLevelsApplied(
        switch (r.stringOrNull('refusal')) {
          'flags_moved' => SetupLevelsOutcome.flagsMoved,
          'journey_moved' => SetupLevelsOutcome.journeyMoved,
          _ => SetupLevelsOutcome.applied,
        },
        moved: r.strings('moved'),
      );
    } on Object catch (e, st) {
      if (e is! PostgrestException || !isMissingFunction(e)) rethrow;
      TraceLogger.instance.log(TraceLevel.debug, 'workspace', 'apply_setup_levels_v1: not on this server', error: e, stackTrace: st);
      return const SetupLevelsApplied(SetupLevelsOutcome.unsupported);
    }
  }

  @override
  Future<int> saveSetupJourney(
    String workspaceId, {
    required SetupAnswers answers,
    required SetupLevelVector levels,
    required int? expectedVersion,
    required String requestId,
    SetupProvenance? provenance,
  }) async {
    try {
      final saved = await _client.rpc<Object?>(
        // #3703 -- the save that names the sources (1137); without them, the old save keeps the stored ones
        provenance == null ? 'save_setup_journey' : 'save_setup_journey_v2',
        params: {
          'p_workspace_id': workspaceId,
          'p_answers': answers.toJson(),
          'p_levels': {
            for (final MapEntry(:key, :value) in levels.entries)
              key.name: value,
          },
          'p_expected_version': expectedVersion,
          'p_request_id': requestId,
          if (provenance != null) ...{
            'p_answer_sources': provenance.storedAnswerSources,
            'p_level_sources': provenance.storedLevelSources,
            'p_undecided': provenance.undecided.toList()..sort(),
            'p_catalogue_version': provenance.catalogueVersion ?? setupCatalogueVersion,
          },
        },
      );
      return JsonReader.of(saved, context: 'save_setup_journey')
          .integer('version');
    } on PostgrestException catch (e, st) {
      // trace-exempt: rethrown typed; the levels screen shows the conflict.
      if (!SetupJourneyConflict.isConflict(e.code, e.message)) rethrow;
      Error.throwWithStackTrace(SetupJourneyConflict(e.message), st);
    }
  }

  @override
  Future<void> recordStepTiming(SetupStepObservation observation) =>
      _client.rpc<Object?>(
        'record_setup_step_timing',
        params: {
          'p_workspace_id': observation.workspaceId,
          'p_step': observation.step,
          'p_opened_at': observation.openedAt.toUtc().toIso8601String(),
          'p_seconds': observation.duration.inSeconds,
        },
      );

  /// A draft write; the server's "changed by someone else" as its type.
  Future<Object?> _drafts(String fn, Map<String, Object?> params) async {
    try {
      return await _client.rpc<Object?>(fn, params: params);
    } on PostgrestException catch (e, st) {
      // trace-exempt: rethrown typed; the step page shows the conflict.
      if (!SetupDraftConflict.isConflict(e.code, e.message)) rethrow;
      Error.throwWithStackTrace(SetupDraftConflict(e.message), st);
    }
  }
}
