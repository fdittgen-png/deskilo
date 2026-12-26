// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_hint.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/observe/command_outcome.dart';
import '../../../../core/observe/task_observer.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/page_measures.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../../workspace/domain/member.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/decision_tasks.dart';
import '../../domain/validation_policy.dart';
import '../../domain/workspace_event.dart';
import '../../providers/event_providers.dart';
import '../event_labels.dart';
import '../rule_deciders_text.dart';
import '../validation_workflow.dart';
import '../widgets/policy_editor_sheet.dart';
import '../widgets/validation_policy_card.dart';

/// Card order: the workspace default first, then the money-ish types the
/// quorum protocol was built for, then the rest.
const _cardTypes = [
  EventType.payment,
  EventType.expense,
  EventType.serviceCharge,
  EventType.quota,
  EventType.reservationDelete,
  EventType.invoiceWriteoff,
  EventType.roleChange,
  EventType.memberJoin,
  EventType.reservation,
  EventType.spaceReservation,
  EventType.invoicePayment,
  // #816 — no `adjustment` card: nothing emits that event type and
  // respond_to_event has no branch for it; a rule on it ruled nothing.
  // #739 — the price-negotiation domain existed on the server from day
  // one but never had its card here: it was only configurable through
  // the default rule. #767 closes that gap alongside its own domain.
  EventType.priceNegotiation,
  EventType.expenseSchedule,
  // #828 — a shared expense split over the members.
  EventType.expenseRepartition,
  // #833 — an early departure the member asks to stop paying for,
  // and an admin clearing somebody's usage record.
  EventType.usageCorrection,
  EventType.usageRecordDelete,
  // #881 — a member's payment conditions, changed by request.
  EventType.paymentTermsChange,
  // #982 — the six domains that had no policy.
  EventType.invoiceIssue,
  EventType.invoiceVoid,
  EventType.refund,
  EventType.memberStatusChange,
  EventType.subscriptionChange,
  EventType.matrixChange,
  // #2569 — a lease's notice, and a rent change above a minimum.
  EventType.leaseChange,
  // #2575 — a bill above the rent a contract expects.
  EventType.commitmentVariance,
  // #3635 -- a late check-in to a class, reviewed before it counts
  EventType.sessionLateCheckIn,
  // #5255 -- a practitioner's request for a substitute, decided by those who plan sessions
  EventType.sessionSubstitute,
  // a member's request to be away
  EventType.memberAbsence,
  // the time a member recorded on a project
  EventType.projectTime,
  // a practitioner's room reservation, where the business approves them
  EventType.sessionRoomReservation,
];

/// A pickable validator: an active non-owner admin (owners always may
/// validate, so they are never listed in the specific-admins picker).

/// Owner-only editor for the workspace's validation policies (#131, epic
/// #121, ADR 0008): how many accepts a pending event needs and who may
/// provide them — per event type, with a workspace-wide default. The
/// server (migration 0017) enforces the rules; this screen only edits
/// their source of truth.
class ValidationSettingsScreen extends ConsumerWidget {
  const ValidationSettingsScreen({super.key});



  /// Reads the rules again, and with them for whom each request waits.
  void _readRulesAgain(WidgetRef ref) => ref
    ..invalidate(validationPoliciesProvider)
    ..invalidate(decisionOverviewProvider);

  /// The rule for [eventType] as its editor opens it: what applies now, by [base], in the row [own] when there is one.
  /// The editor starts at what is stored, so that saving one part leaves the others as they were.
  static ValidationPolicy _draftOf(
    ValidationPolicy base, {
    required ValidationPolicy? own,
    required String? eventType,
    required String workspaceId,
  }) =>
      ValidationPolicy(
        id: own?.id,
        workspaceId: workspaceId,
        eventType: eventType,
        requiredCount: base.requiredCount,
        adminsMayValidate: base.adminsMayValidate,
        eligibleAdminIds: base.eligibleAdminIds,
        ownerRequired: base.ownerRequired,
        validatorScope: base.validatorScope,
        ownerMaySelfValidate: base.ownerMaySelfValidate,
        sequential: base.sequential,
        minAmountCents: base.minAmountCents,
        // never inherited: the exception is per-row and only ever
        // means anything on the reservation_delete row.
        autoValidateAdmin: own?.autoValidateAdmin ?? false,
        autoValidateOwner: own?.autoValidateOwner ?? false,
      );

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, {
    required String? eventType,
    required String label,
  }) async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    final policies = ref.read(validationPoliciesProvider).settled ?? const [];
    final members = ref.read(workspaceMembersProvider).settled ?? const [];
    final names = ref.read(memberNamesProvider).settled ?? const {};

    // Start from the stored own row when there is one, else from the
    // effective policy (default row / built-ins) so "customize" begins at
    // what currently applies.
    final own = policies.where((p) => p.eventType == eventType).firstOrNull;
    final base = own ??
        (eventType == null
            ? ValidationPolicy.defaults(workspace.id, null)
            : policyFor(eventType, policies));
    final draft = _draftOf(base, own: own, eventType: eventType, workspaceId: workspace.id);
    final admins = <AdminChoice>[
      for (final m in members)
        if (m.isAdmin && !m.isOwner && m.status == MemberStatus.active)
          (id: m.id, name: names[m.id] ?? m.id),
    ];
    final ownerCount = members
        .where((m) => m.isOwner && m.status == MemberStatus.active)
        .length;
    // #732 — every active non-owner is a candidate for a LISTED rule.
    final people = <AdminChoice>[
      for (final m in members)
        if (!m.isOwner && m.status == MemberStatus.active)
          (id: m.id, name: names[m.id] ?? m.id),
    ];
    final features = ref.read(enabledFeaturesSyncProvider);
    final scopesOn = features.contains(WorkspaceFeature.validationScopes);
    final chainOn = features.contains(WorkspaceFeature.validationChain);

    final result = await showTask<ValidationPolicy>(
      context,
      size: TaskSize.standard,
      builder: (context) => PolicyEditorSheet(
        title: label,
        initial: draft,
        admins: admins,
        people: people,
        ownerCount: ownerCount,
        currency: workspace.currencyCode,
        scopesOn: scopesOn,
        chainOn: chainOn,
      ),
    );
    if (result == null) taskObserver.step(EventActions.cancelValidationRule);
    if (result == null || !context.mounted) return;
    // #1884 B — which type's rule (never its approvers), then the result.
    final attempt = taskObserver.attempt(EventActions.saveValidationRule,
        target: eventType ?? validationDefaultRule);
    try {
      await observeSetting(attempt,
          () => ref.read(eventRepositoryProvider).upsertValidationPolicy(result));
    } on Object catch (e, st) {
      debugPrint('upsert validation policy failed: $e\n$st');
      TraceLogger.instance.error('events', 'upsert validation policy failed',
          error: e, stackTrace: st);
      if (!context.mounted) return;
      AppSnack.error(
        context,
        l10n.workspaceGenericError,
      );
      return;
    }
    _readRulesAgain(ref);
    if (!context.mounted) return;
    AppSnack.success(
      context,
      l10n.validationSaved,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final policiesAsync = ref.watch(validationPoliciesProvider);
    // [_edit] copies the rules, the members and their names once: its cards
    // wait until all of them are the open business's own.
    final standIn = readsStandIn(ref, [validationPoliciesProvider, workspaceMembersProvider], settled: true);
    ref.watch(memberNamesProvider);
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id ?? '';

    return Scaffold(
      appBar: pageBar(context,
        title: l10n.validationTitle,
      ),
      body: standIn ?? AsyncReadBody<List<ValidationPolicy>>(
        value: policiesAsync,
        onRetry: () => ref.invalidate(validationPoliciesProvider),
        data: (policies) => _rules(context, ref, policies, workspaceId),
      ),
    );
  }

  /// #4795 slice 6 -- a settings page: each process a rule interrupts is a section, named with what waits while a
  /// rule in it is pending, beside its rules at the desk and above them on a phone. Built whole (#3892): each rule
  /// is a control a person changes, and a lazily built list would drop the rows Tab passes.
  Widget _rules(BuildContext context, WidgetRef ref, List<ValidationPolicy> policies, String workspaceId) {
    final l10n = context.l10n;
    final names = ref.watch(memberNamesProvider).settled ?? const {}; // empty-ok: whoever has no name read is counted
    final me = ref.watch(myMemberProvider).settled?.id;
    final filming = ref.watch(recordingPrivacyProvider);
    // somebody invited who has not joined, or kept without a login, decides nothing
    final people = switch (ref.watch(workspaceMembersProvider).settled) {
      final members? => [
        for (final m in members)
          if (m.status == MemberStatus.active && !m.isManaged) (id: m.id, isOwner: m.isOwner, isAdmin: m.isAdmin, asks: !m.isKiosk),
      ],
      null => null,
    };
    ValidationPolicyCard card(EventType? type, String label) {
      final effective = switch (type) {
        null => policies.where((p) => p.eventType == null).firstOrNull ?? ValidationPolicy.defaults(workspaceId, null),
        _ when policies.isEmpty => ValidationPolicy.defaults(workspaceId, type.dbName),
        _ => policyFor(type.dbName, policies),
      };
      return ValidationPolicyCard(
        label: label,
        effective: effective,
        customized: policies.any((p) => p.eventType == type?.dbName),
        onEdit: () => _edit(context, ref, eventType: type?.dbName, label: label),
        whoNow: people == null
            ? null
            : ruleDecidersText(l10n, effective, people, names: names, me: me, filming: filming),
      );
    }

    return SectionedPage(
      id: 'validation',
      header: [
        // #606 — contextual how-to; gated inside the widget.
        const HelpHint(HelpHintId.validation),
        // #840 — the invariant every rule below sits on, said once and in plain words, because a rule nobody can
        // read is a rule nobody trusts.
        KitCard(
          key: const Key('validation-no-self-banner'),
          padding: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Icons.gavel_outlined),
            title: Text(l10n.validationNoSelfTitle),
            subtitle: Align(
              alignment: AlignmentDirectional.centerStart,
              child: ConstrainedBox(
                // content-fit: a paragraph of three sentences, kept to a line that can be read
                constraints: const BoxConstraints(maxWidth: kReadingColumnWidth),
                child: Text(l10n.validationNoSelfDesc),
              ),
            ),
          ),
        ),
        const FormGap(),
        card(null, l10n.validationDefaultPolicy),
      ],
      // #1221 — grouped by the PROCESS a rule interrupts: finding the rule that was slowing something down no
      // longer means already knowing which event type that thing emitted.
      sections: [
        for (final workflow in ValidationWorkflow.values)
          PageSection(
            id: workflow.name,
            title: workflowName(context, l10n, workflow),
            description: workflowStake(l10n, workflow),
            help: Padding(
              padding: const EdgeInsetsDirectional.only(start: AppSpacing.sm),
              child: ExcludeSemantics(child: Icon(workflowIcon(workflow), color: Theme.of(context).colorScheme.primary)),
            ),
            // Each rule draws its own card, which opens its editor.
            card: false,
            children: [
              for (final type in _cardTypes)
                if (workflowOf(type) == workflow) card(type, eventTypeLabel(l10n, type)),
            ],
          ),
      ],
    );
  }
}
