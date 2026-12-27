// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The kinds of work the workspace itself owns on What needs you: people
// asking to join, features a switched-off prerequisite holds back, the setup
// still owed, and a document language to confirm. Each reads what its own
// screen reads (the members list, the features screen's process status, the
// setup guide or the readiness card, the workspace row).
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/locale/report_language.dart';
import '../../../core/trace/trace_logger.dart';
import '../application/process_status.dart';
import '../domain/attention.dart';
import '../domain/business_kind.dart';
import '../domain/business_profile.dart';
import '../domain/member.dart';
import '../domain/setup_guide_plan.dart';
import '../domain/switched_off_by_kind.dart';
import '../domain/waiting_figures.dart';
import '../domain/workspace.dart';
import '../domain/workspace_feature.dart';
import '../domain/workspace_permission.dart';
import '../domain/workspace_process.dart';
import '../domain/workspace_readiness.dart';
import 'attention_sources.dart';
import 'business_kind_providers.dart';
import 'figured_attention_source.dart';
import 'local_setup_providers.dart';
import 'settings_providers.dart';
import 'workspace_providers.dart';
import 'workspace_schema_providers.dart';

/// The workspace's own sources, in the order lib/app registers them.
final workspaceAttentionSources = [
  _pendingMembersAttention,
  _heldBackAttention,
  _setupAttention,
  _documentLanguageAttention,
];

/// People asking to join: ONE line counting them, for whoever may admit
/// them, the screen it opens asking the same right. Each person is named by
/// identity, so the join request's own decision does not say them twice.
final _pendingMembersAttention = figuredAttentionSource(
  id: 'members',
  permissions: const {WorkspacePermission.manageMembers},
  reads: [workspaceMembersProvider],
  single: (ref, _) async {
    // The row's creation is when the person asked; a member read without
    // its stamp has no known age rather than "today".
    final waits = {
      for (final m in await ref.watch(workspaceMembersProvider.future))
        if (m.status == MemberStatus.pending) m.id: m.system.createdAt,
    };
    return WaitingFigure(count: waits.length, since: oldestOf(waits.values), waits: waits);
  },
  lines: (_) => (figure) => [
    if (figure.count > 0)
      Attention(
        kind: AttentionKind.person,
        subject: 'members',
        action: AttentionAction.admit,
        waitingSince: figure.since,
        count: figure.count,
        // #4840 -- one person waiting opens that person, Approve and Reject
        // in view; several open the list showing only those waiting.
        route: figure.waits.length == 1 ? '/members/${figure.waits.keys.single}' : '/members?chip=pending',
        waits: {for (final MapEntry(key: id, value: since) in figure.waits.entries) 'member:$id': since},
      ),
  ],
);

/// #2332 — switched-on capabilities a switched-off prerequisite holds back,
/// one line per prerequisite, for whoever may configure the space (#4226):
/// the features screen it opens asks the same right.
final _heldBackAttention = AttentionSource(
  id: 'features',
  permissions: const {WorkspacePermission.manageConfiguration},
  reads: [currentWorkspaceProvider],
  lines: (ref) async {
    // #3547 — the business's kinds, watched and never awaited: the list does
    // not wait on the settings, and is made again when they arrive.
    final kinds = ref.watch(businessKindsProvider);
    final profile = ref.watch(businessProfileProvider);
    final schema = ref.watch(currentWorkspaceSchemaProvider);
    final workspace = await ref.watch(currentWorkspaceProvider.future);
    if (workspace == null) return const [];
    final waiting = <WorkspaceFeature, Set<WorkspaceFeature>>{};
    final raw = resolveEnabledFeatures(workspace.featureFlags);
    for (final process in processStatuses(
      raw,
      withoutNeeds: needsLeftOut(workspace.featureFlags, schema),
      internal: notSelectableIn(workspace.countryCode, raw), // #4875
    )) {
      for (final sub in process.subprocesses) {
        for (final held in sub.heldBack) {
          (waiting[held.waitingFor] ??= {}).add(held.feature);
        }
      }
    }
    // #3547 — a parent the business's own kind keeps off (the places of a
    // practice) holds its stored children dormant: that is its choice, not
    // setup left to do, and no line is made of it.
    final dormant = _keptOffByKind(waiting.keys, kinds, profile);
    return [
      for (final e in waiting.entries)
        if (!dormant.contains(e.key))
          Attention(
            kind: AttentionKind.configuration,
            subject: e.key.name,
            action: AttentionAction.unblock,
            count: e.value.length,
            route: '/features',
          ),
    ];
  },
);

/// The setup a configurer still owes the space. #2867 — with the setup guide
/// on, the open steps before its first goal, at most two, by the plan the
/// guide's page and its banner show, none once the goal is reached;
/// without it, the required readiness sections someone in the business can
/// configure — a section waiting for the operator, or one that cannot be
/// verified or reached, is nothing anybody here can act on.
final _setupAttention = AttentionSource(
  id: 'setup',
  permissions: const {WorkspacePermission.manageConfiguration},
  reads: [workspaceSetupStatusProvider, workspaceReadinessProvider],
  lines: (ref) async {
    final guide = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.setupGuide);
    final finished = ref.watch(finishedSetupProvider);
    final workspaceId = await currentWorkspaceId(ref);
    if (workspaceId == null) return const [];
    if (guide) {
      // A finished setup has no step to do: it is not asked for again.
      if (finished.known) return const [];
      // Waits for the status itself; the visible status is that read, made
      // again when the business's shape arrives.
      await ref.watch(workspaceSetupStatusProvider(workspaceId).future);
      final status = ref
          .watch(visibleSetupStatusProvider(workspaceId))
          .requireValue;
      final open = SetupGuidePlan.of(status).openOfGoal;
      // Without the settings the answer is early: the app may still name a
      // goal from the kind of business they state.
      finished.known =
          (status.firstGoal?.reached ?? false) ||
          (status.finished && open.isEmpty && ref.watch(currentSettingsProvider).hasValue);
      return [
        for (final s in open)
          Attention(
            kind: AttentionKind.configuration,
            subject: s.step,
            action: AttentionAction.setUpStep,
            route: s.route,
          ),
      ];
    }
    final sections = await ref.watch(
      workspaceReadinessProvider(workspaceId).future,
    );
    return [
      for (final s in sections)
        if (s.required &&
            s.area != ReadinessArea.unknown &&
            s.state == ReadinessState.needsConfiguration)
          Attention(
            kind: AttentionKind.configuration,
            subject: readinessSectionCode(s.area) ?? '',
            action: AttentionAction.setUp,
            route: s.route,
          ),
    ];
  },
);

/// #3850 — the business's document language, which the server gave a
/// business of a country with several shipped languages, for a configurer
/// who may also open the settings where it is confirmed. Never a blocking
/// screen.
final _documentLanguageAttention = AttentionSource(
  id: 'language',
  permissions: const {
    WorkspacePermission.manageConfiguration,
    WorkspacePermission.workspaceSettings,
  },
  reads: [currentWorkspaceProvider],
  lines: (ref) async {
    final reference = ref
        .watch(readyWorkspaceContextProvider)
        ?.taxReference
        .set;
    final workspace = await ref.watch(currentWorkspaceProvider.future);
    if (workspace == null ||
        !_documentLanguageToConfirm(workspace, reference)) {
      return const [];
    }
    return const [
      Attention(
        kind: AttentionKind.configuration,
        subject: 'documentLanguage',
        action: AttentionAction.confirmLanguage,
      ),
    ];
  },
);

/// Whether [workspace]'s document language waits for a configurer: its
/// country has several shipped languages, and the language is missing or was
/// given by the server and not yet confirmed.
bool _documentLanguageToConfirm(
  Workspace workspace,
  TaxReferenceSet? reference,
) =>
    choosesDocumentLanguage(
      reference?.documentLanguagesOf(workspace.countryCode)?.languages ??
          const [],
    ) &&
    (!workspace.documentLanguageConfirmed ||
        !documentLanguagesShipped.contains(workspace.defaultLocale));

/// The [parents] the business's kind keeps off. Until the kinds and the
/// profile are both read, and when one of them cannot be, nothing is kept off:
/// every waiting line stays, the conservative answer.
Set<WorkspaceFeature> _keptOffByKind(
  Iterable<WorkspaceFeature> parents,
  AsyncValue<List<BusinessKind>> kinds,
  AsyncValue<BusinessProfile> profile,
) => switch ((kinds, profile)) {
  (AsyncData(value: final kinds), AsyncData(value: final profile)) => {
    for (final parent in parents)
      if (switchedOffByKind(parent, profile, kinds)) parent,
  },
  (AsyncError(:final error, :final stackTrace), _) ||
  (_, AsyncError(:final error, :final stackTrace)) => () {
    TraceLogger.instance.warn(
      'workspace',
      'business kind unreadable for the attention list',
      error: error,
      stackTrace: stackTrace,
    );
    return const <WorkspaceFeature>{};
  }(),
  _ => const <WorkspaceFeature>{},
};
