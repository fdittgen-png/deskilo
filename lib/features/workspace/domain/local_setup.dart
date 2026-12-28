// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1656 group 5 — what a space must set up locally for the features a
// template switches on (0280): its legal identity, how members pay, a
// payment provider, an e-invoice platform, a site. Never carried by a
// template, never guessed; only named, with where it is filled in.

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/navigation/routes.dart';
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

  /// Who gives the classes a configuration brought: it never carries a person.
  classTeacher,

  /// The prices a configuration states in a currency this business may not count in.
  prices,

  /// The one piece that keeps the first goal of the business from being done: [LocalSlot.piece].
  goalPiece,
  unknown,
}

class LocalSlot {
  const LocalSlot({
    required this.kind,
    required this.required,
    required this.route,
    this.filled,
    this.eventType,
    this.names = const [],
    this.currency = '',
    this.appointments = false,
    this.piece,
  });

  /// The [piece] that is missing before the first goal, repaired on [route].
  const LocalSlot.goalPiece(SetupGoalPiece this.piece, {required this.route})
    : kind = LocalSlotKind.goalPiece,
      required = true,
      filled = false,
      eventType = null,
      names = const [],
      currency = '',
      appointments = false;

  /// The same choice of a person for services that are all appointments: who gives them is entered with the
  /// practitioners, not in the timetable.
  LocalSlot forAppointments() => LocalSlot(
    kind: kind,
    required: required,
    route: Routes.sessionPractitioners,
    filled: filled,
    eventType: eventType,
    names: names,
    currency: currency,
    appointments: true,
  );

  /// For [LocalSlotKind.classTeacher]: whether the services are appointments and no classes.
  final bool appointments;

  /// What is missing, for [LocalSlotKind.goalPiece].
  final SetupGoalPiece? piece;

  /// The rows it is about, for [LocalSlotKind.classTeacher] and [LocalSlotKind.prices].
  final List<String> names;

  /// The currency the configuration's prices are in, for [LocalSlotKind.prices].
  final String currency;

  /// #1657 — for [LocalSlotKind.namedValidators]: which policy.
  final String? eventType;

  final LocalSlotKind kind;

  /// Recommended rather than needed when false.
  final bool required;

  /// Where it is filled in.
  final String route;

  /// Null when describing a template (nothing to check yet).
  final bool? filled;

  /// The server's word for each slot this app names.
  static const _kinds = {
    'legal_identity': LocalSlotKind.legalIdentity,
    'payment_details': LocalSlotKind.paymentDetails,
    'payment_provider': LocalSlotKind.paymentProvider,
    'einvoice_platform': LocalSlotKind.einvoicePlatform,
    'site': LocalSlotKind.site,
    'named_validators': LocalSlotKind.namedValidators,
    'class_teacher': LocalSlotKind.classTeacher,
    'prices': LocalSlotKind.prices,
  };

  /// One slot as the server sends it; a slot this app does not name is [LocalSlotKind.unknown].
  factory LocalSlot._fromJson(Map<Object?, Object?> json) {
    final r = JsonReader.of(json, context: 'local_slot');
    final kind = _kinds[r.stringOrNull('slot')] ?? LocalSlotKind.unknown;
    return LocalSlot(
      kind: kind,
      required: r.boolOr('required', fallback: true),
      route: _routeOf(kind, r.stringOrNull('route')),
      // absent for a configuration nobody has applied yet: there is nothing to check
      filled: r.json.containsKey('filled') ? r.boolOr('filled', fallback: false) : null,
      eventType: r.stringOrNull('event_type'),
      names: [for (final n in r.list('names')) ?n?.toString()],
      currency: r.stringOr('currency'),
    );
  }

  /// Where [kind] is filled in. The server names the services page for a teacher, but who gives a class is chosen in
  /// the timetable; for the rest its [route] stands, and the settings where it is none.
  static String _routeOf(LocalSlotKind kind, String? route) {
    if (kind == LocalSlotKind.classTeacher) return '/sessions/timetable';
    return route != null && route.startsWith('/') ? route : '/settings';
  }

  /// The slots in the server's answer [json], in its order.
  static List<LocalSlot> listFromJson(Object? json) => [
    for (final s in json is List ? json : const [])
      if (s is Map) LocalSlot._fromJson(s),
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
