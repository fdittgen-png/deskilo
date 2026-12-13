// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1247 — the decision surface's data, from the providers that already
// compute each signal.
//
// `docs/ux/DECISION_SURFACE.md` inventoried every candidate and put
// eight in and four out. The rule it applies is the whole design:
//
//   A line appears here only when a person must decide or act. A number
//   nobody can act on is information, and information belongs to the
//   screen that owns it.
//
// So nothing here fetches anything new: occupancy, balances and unread
// counts stay where they are precisely because none of them is a
// decision. What this assembles is the subset of the inventory whose
// sources are already providers, and the ranking lives in
// `domain/attention.dart` so the ORDER can be argued with in a unit
// test rather than read off a screen.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/locale/report_language.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';
import '../../events/domain/workspace_event.dart';
import '../../events/providers/event_providers.dart';
import '../../money/providers/money_providers.dart';
import '../application/process_status.dart';
import '../domain/attention.dart';
import '../domain/business_kind.dart';
import '../domain/business_profile.dart';
import '../domain/member.dart';
import '../domain/setup_status.dart';
import '../domain/switched_off_by_kind.dart';
import '../domain/workspace.dart';
import '../domain/workspace_feature.dart';
import '../domain/workspace_permission.dart';
import '../domain/workspace_process.dart';
import '../domain/workspace_readiness.dart';
import 'business_kind_providers.dart';
import 'local_setup_providers.dart';
import 'workspace_providers.dart';

part 'attention_providers.g.dart';

/// Whether [type] is somebody's money leaving rather than somebody
/// waiting.
///
/// A payment awaiting confirmation delays cash; a join request delays a
/// person. Both are decisions, and the design ranks them differently
/// because what the delay costs is different.
bool _isMoneyEvent(EventType type) => const {
      EventType.payment,
      EventType.invoicePayment,
      EventType.expense,
      EventType.adjustment,
      EventType.serviceCharge,
    }.contains(type);

/// Everything waiting on this person, in the order they should meet it.
///
/// Three of the inventory's eight signals so far — the events awaiting
/// my decision (split by what the delay costs), the join requests, and
/// the month's members with billable data and no invoice. The rest —
/// reminders due, a schema behind the app, doctor findings, a
/// capability held back by a prerequisite — have providers of their own
/// and are the next checkpoint; each is one more entry in this list,
/// not a change to the ranking.
@riverpod
Future<List<Attention>> attention(Ref ref) async {
  final items = <Attention>[];
  final now = ref.watch(clockProvider).now();
  // #3850 — the workspace's own reference, watched before the first await.
  final reference = ref.watch(readyWorkspaceContextProvider)?.taxReference.set;
  // #3925 — who sees the finances, and where the payments are read, before
  // the first await.
  final permissions = ref.watch(myPermissionsProvider);
  final features = ref.watch(enabledFeaturesSyncProvider);
  final payments = ref.watch(paymentGatewayRepositoryProvider);
  // #3547 — the business's kinds, watched and never awaited: the list does
  // not wait on the settings, and is made again when they arrive.
  final kinds = ref.watch(businessKindsProvider);
  final profile = ref.watch(businessProfileProvider);

  // Events awaiting MY decision. `myPendingEventsProvider` already
  // applies the validation policy and the caller's own permissions, so
  // nothing is trimmed twice.
  for (final event in await ref.watch(myPendingEventsProvider.future)) {
    items.add(
      Attention(
        kind:
            _isMoneyEvent(event.type) ? AttentionKind.money : AttentionKind.person,
        subject: event.type.dbName,
        action: AttentionAction.decide,
        waitingSince: event.createdAt,
        about: (
          memberId: event.subjectMemberId,
          amountMinor: event.payloadAmountMinor,
          on: event.payloadStart,
        ), // #4825
      ),
    );
  }

  // Join requests: somebody is blocked on an answer.
  final members = await ref.watch(workspaceMembersProvider.future);
  final pending =
      members.where((m) => m.status == MemberStatus.pending).toList();
  if (pending.isNotEmpty) {
    items.add(
      Attention(
        kind: AttentionKind.person,
        subject: 'members',
        action: AttentionAction.admit,
        // The oldest of them, so the line's age is the wait that has
        // gone on longest rather than the most recent arrival.
        // `joinedAt` is null until the join is confirmed, which is
        // exactly the state these are in — so an unknown wait reads as
        // "now" rather than sorting to the top of its rank on a null.
        waitingSince: pending
            .map<DateTime>((m) => m.joinedAt ?? now)
            .reduce((a, b) => a.isBefore(b) ? a : b),
        count: pending.length,
        // #4840 -- one person waiting opens that person, Approve and Reject
        // in view; several open the list showing only those waiting.
        route: pending.length == 1 ? '/members/${pending.single.id}' : '/members?chip=pending',
      ),
    );
  }

  final issue = await _issueLine(ref, permissions, features, now);
  if (issue != null) items.add(issue);

  // #2332 — configuration that is not doing what it says: switched-on
  // capabilities a switched-off prerequisite holds back (one line per
  // prerequisite), and the setup steps the space still REQUIRES.
  final workspace = await ref.watch(currentWorkspaceProvider.future);
  if (workspace != null) {
    // #3925 — payments the provider reversed that nobody who sees the
    // finances has looked at: the books may still need correcting.
    items.addAll(
      await _reversalLines(
        permissions,
        () => payments.fetchPaymentIntents(workspace.id),
        (p) => p.awaitsReview,
        (p) => p.reversedAt,
        now,
      ),
    );
    final waiting = <WorkspaceFeature, Set<WorkspaceFeature>>{};
    final raw = resolveEnabledFeatures(workspace.featureFlags);
    for (final process in processStatuses(
      raw,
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
    waiting.removeWhere((parent, _) => dormant.contains(parent));
    // #4226 — a line that opens the features screen is for whoever may
    // configure the space, as its setup lines are.
    final configurable = permissions.contains(
      WorkspacePermission.manageConfiguration,
    )
        ? waiting.entries
        : <MapEntry<WorkspaceFeature, Set<WorkspaceFeature>>>[];
    for (final e in configurable) {
      items.add(
        Attention(
          kind: AttentionKind.configuration,
          subject: e.key.name,
          action: AttentionAction.unblock,
          waitingSince: now,
          count: e.value.length,
          route: '/features',
        ),
      );
    }
    if (ref
        .watch(myPermissionsProvider)
        .contains(WorkspacePermission.manageConfiguration)) {
      items.addAll(await _setupLines(ref, workspace.id, now));
      if (_documentLanguageToConfirm(workspace, reference)) {
        items.add(
          Attention(
            kind: AttentionKind.configuration,
            subject: 'documentLanguage',
            action: AttentionAction.confirmLanguage,
            waitingSince: now,
          ),
        );
      }
    }
  }

  return rankAttention(items);
}

/// #3925 — ONE line for the payments a provider reversed that wait to be
/// looked at, for whoever sees the finances (the pair that reads payment
/// intents); none for anyone else, and none when nothing waits. [read] is only
/// called for them.
Future<List<Attention>> _reversalLines<T>(
  Set<WorkspacePermission> permissions,
  Future<List<T>> Function() read,
  bool Function(T) waits,
  DateTime? Function(T) since,
  DateTime now,
) async {
  if (!permissions.contains(WorkspacePermission.viewFinances) &&
      !permissions.contains(WorkspacePermission.issueInvoices)) {
    return const [];
  }
  final reversed = (await read()).where(waits).toList();
  if (reversed.isEmpty) return const [];
  return [
    Attention(
      kind: AttentionKind.money,
      subject: 'reversals',
      action: AttentionAction.reviewReversals,
      waitingSince: reversed
          .map<DateTime>((p) => since(p) ?? now)
          .reduce((a, b) => a.isBefore(b) ? a : b),
      count: reversed.length,
      route: '/money/payments',
    ),
  ];
}

/// #3850 — whether [workspace]'s document language waits for a configurer:
/// its country has several shipped languages, and the language is missing or
/// was given by the server and not yet confirmed. Never a blocking screen.
bool _documentLanguageToConfirm(Workspace workspace, TaxReferenceSet? reference) =>
    choosesDocumentLanguage(
      reference?.documentLanguagesOf(workspace.countryCode)?.languages ?? const [],
    ) &&
    (!workspace.documentLanguageConfirmed ||
        !documentLanguagesShipped.contains(workspace.defaultLocale));

/// The setup a configurer still owes the space. #2867 — with the setup
/// guide on, the steps its next milestone can take now, by the guide's
/// own status; without it, the required readiness sections.
Future<List<Attention>> _setupLines(
  Ref ref,
  String workspaceId,
  DateTime now,
) async {
  try {
    if (ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.setupGuide)) {
      final status =
          await ref.watch(workspaceSetupStatusProvider(workspaceId).future);
      return [
        for (final s in status.toDo)
          if (s.state == SetupStepState.needsConfiguration)
            Attention(
              kind: AttentionKind.configuration,
              subject: s.step,
              action: AttentionAction.setUpStep,
              waitingSince: now,
              route: s.route,
            ),
      ];
    }
    final sections =
        await ref.watch(workspaceReadinessProvider(workspaceId).future);
    return [
      for (final s in sections)
        if (s.required &&
            s.area != ReadinessArea.unknown &&
            s.state != ReadinessState.ready &&
            s.state != ReadinessState.notApplicable)
          Attention(
            kind: AttentionKind.configuration,
            subject: readinessSectionCode(s.area) ?? '',
            action: AttentionAction.setUp,
            waitingSince: now,
            route: s.route,
          ),
    ];
  } on Object catch (e, st) {
    // The guide and the readiness card say the same thing on their own
    // screens; a refusal here must not cost the person the rest of the
    // list.
    TraceLogger.instance.warn('workspace', 'attention: setup unread',
        error: e, stackTrace: st);
    return const [];
  }
}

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

/// The month's members with billable data and no invoice yet. ONE line for
/// the decision, not one per member: *issue for 7 members*. #4226 — only for
/// whoever may issue invoices, who reads the whole register (0131), so
/// everyone who sees the line reads the same number; it opens the invoices
/// screen, or the wizard where that feature is on, never a redirect.
Future<Attention?> _issueLine(
  Ref ref,
  Set<WorkspacePermission> permissions,
  Set<WorkspaceFeature> features,
  DateTime now,
) async {
  if (!permissions.contains(WorkspacePermission.issueInvoices)) return null;
  final overview = await ref.watch(invoicingOverviewProvider.future);
  if (overview.toInvoice.isEmpty) return null;
  return Attention(
    kind: AttentionKind.month,
    subject: 'invoicing',
    action: AttentionAction.issue,
    waitingSince: now,
    count: overview.toInvoice.length,
    route: features.contains(WorkspaceFeature.invoicingWizard)
        ? '/invoicing/wizard'
        : '/invoices',
  );
}
