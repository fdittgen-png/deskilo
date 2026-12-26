// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1656 group 5 — what a space must set up locally for the features a
// template switches on (0280): its legal identity, how members pay, a
// payment provider, an e-invoice platform, a site. Never carried by a
// template, never guessed; only named, with where it is filled in.

import 'setup_journey.dart';
import 'setup_levels.dart';
import 'setup_status.dart';
import 'setup_step_draft.dart';
import 'setup_step_timing.dart';
import 'workspace_readiness.dart';

enum LocalSlotKind {
  legalIdentity,
  paymentDetails,
  paymentProvider,
  einvoicePlatform,
  site,
  namedValidators,
  unknown,
}

class LocalSlot {
  const LocalSlot({
    required this.kind,
    required this.required,
    required this.route,
    this.filled,
    this.eventType,
  });

  /// #1657 — for [LocalSlotKind.namedValidators]: which policy.
  final String? eventType;

  final LocalSlotKind kind;

  /// Recommended rather than needed when false.
  final bool required;

  /// Where it is filled in.
  final String route;

  /// Null when describing a template (nothing to check yet).
  final bool? filled;

  static List<LocalSlot> listFromJson(Object? json) => [
    for (final s in json is List ? json : const [])
      if (s is Map)
        LocalSlot(
          kind: switch (s['slot']) {
            'legal_identity' => LocalSlotKind.legalIdentity,
            'payment_details' => LocalSlotKind.paymentDetails,
            'payment_provider' => LocalSlotKind.paymentProvider,
            'einvoice_platform' => LocalSlotKind.einvoicePlatform,
            'site' => LocalSlotKind.site,
            'named_validators' => LocalSlotKind.namedValidators,
            _ => LocalSlotKind.unknown,
          },
          required: s['required'] != false,
          route: s['route'] is String && '${s['route']}'.startsWith('/')
              ? s['route'] as String
              : '/settings',
          filled: s['filled'] is bool ? s['filled'] as bool : null,
          eventType: s['event_type'] is String ? s['event_type'] as String : null,
        ),
  ];
}

abstract interface class LocalSetupRepository {
  /// What [templateId] will need locally.
  Future<List<LocalSlot>> templateNeeds(String templateId);

  /// What [workspaceId] still lacks for the features it has on.
  Future<List<LocalSlot>> readiness(String workspaceId);

  /// #1636 — each setup section of [workspaceId] and its state.
  Future<List<ReadinessSection>> sections(String workspaceId);

  /// The invoices [workspaceId] issued from a site that needs a business of its own: the page after the invoice
  /// [before], the first one without it. Null when this server has no such list or the reader may not see it.
  Future<ForeignSiteInvoicePage?> foreignSiteInvoices(String workspaceId, {String? before});

  /// 0307 — sets the optional section [section] (the server's name) aside
  /// for later, at its current state. The server refuses a required or a
  /// ready one.
  Future<void> acknowledgeSection(String workspaceId, String section);

  /// 0307 — takes [section] back: it is next again when it is open.
  Future<void> clearAcknowledgement(String workspaceId, String section);

  /// #2869 — every setup step of [workspaceId] and the four milestones
  /// (`workspace_setup_status`, 0539).
  Future<SetupStatus> setupStatus(String workspaceId);

  /// Stores [goal] as what [workspaceId] wants to have done first; null for no goal in the guide any more. Throws
  /// [SetupGoalOff] when the server offers that goal no longer.
  Future<void> chooseFirstGoal(String workspaceId, SetupGoal? goal);

  /// 0545 — marks the guide's step [step] done when the server cannot
  /// verify it, else sets the optional step aside for later. The server
  /// refuses a required step it verifies and one with nothing left to do.
  Future<void> acknowledgeStep(String workspaceId, String step);

  /// 0545 — takes [step] back: it is open again.
  Future<void> clearStepAcknowledgement(String workspaceId, String step);

  /// #2869 — the draft [step] of [workspaceId] holds, or null.
  Future<SetupStepDraft?> stepDraft(String workspaceId, String step);

  /// #2869 — stores [payload] as [step]'s draft against [expectedVersion]
  /// (null: there was no draft). Throws [SetupDraftConflict] when the draft
  /// moved since; the same [requestId] answers its first write again.
  Future<SetupDraftWrite> saveStepDraft(
    String workspaceId,
    String step, {
    required Map<String, Object?> payload,
    required int? expectedVersion,
    required String requestId,
  });

  /// #2869 — discards [step]'s draft at [expectedVersion]; false when there
  /// was none. Throws [SetupDraftConflict] when it moved since.
  Future<bool> discardStepDraft(
    String workspaceId,
    String step, {
    required int? expectedVersion,
  });

  /// #2868 — the answers and levels saved for [workspaceId], or null.
  Future<SetupJourney?> setupJourney(String workspaceId);

  /// #2868 — stores [answers] and [levels] against [expectedVersion]
  /// (null: nothing was saved yet) and answers the new version. Throws
  /// [SetupJourneyConflict] when the journey moved since; the same
  /// [requestId] answers its first write again. #3703 -- with [provenance], the sources and the undecided answers are
  /// stored too; without, the stored ones are kept (except for a value this save changes).
  Future<int> saveSetupJourney(
    String workspaceId, {
    required SetupAnswers answers,
    required SetupLevelVector levels,
    required int? expectedVersion,
    required String requestId,
    SetupProvenance? provenance,
  });

  /// #3713 -- applies the features of a level change and saves the journey as one change (`apply_setup_levels_v1`,
  /// 1175): both are written, or nothing is and the answer says what moved; [SetupLevelsOutcome.unsupported] on a
  /// server from before it, where the app keeps its two writes.
  Future<SetupLevelsApplied> applySetupLevelsWhole(String workspaceId, SetupLevelsRequest request);

  /// 9999 — reports one finished session on a step. The same session
  /// (workspace, step, opened at) reported again changes nothing; the
  /// server keeps no person with it, and none while the workspace films
  /// with invented people.
  Future<void> recordStepTiming(SetupStepObservation observation);
}

/// #3713 -- what applying a level change whole did: both written, or nothing because the features or the journey moved.
enum SetupLevelsOutcome {
  applied,
  flagsMoved,
  journeyMoved,

  /// The server has no `apply_setup_levels_v1`: nothing was written, the app writes the features, then the journey.
  unsupported,
}

/// #3713 -- one level change and the journey it is saved with: the features against the read-set they were planned on
/// ([expected]), the answers and levels against the journey version read ([expectedVersion]).
typedef SetupLevelsRequest = ({
  Map<String, bool> flags,
  Map<String, bool> expected,
  SetupAnswers answers,
  SetupLevelVector levels,
  int? expectedVersion,
  String requestId,
  SetupProvenance? provenance,
});

/// #3713 -- the answer of [LocalSetupRepository.applySetupLevelsWhole]: its [outcome] and the features that [moved].
class SetupLevelsApplied {
  const SetupLevelsApplied(this.outcome, {this.moved = const []});

  final SetupLevelsOutcome outcome;
  final List<String> moved;
}
