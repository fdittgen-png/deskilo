// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The parts of the choice of the work for an invoice: a line that can be ticked, a line that cannot and why, what the
// ticked lines come to, and the notice of an order of the project that is invoiced already.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/adaptive/task_session.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/inline_banner.dart';
import '../../money/domain/customer_order.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project.dart';
import '../providers/project_providers.dart';
import 'project_words.dart';

/// One entry that is ready: its tick, its name, its net [amount] and its [line]. The whole line ticks it.
class ProjectChoiceLine extends StatelessWidget {
  const ProjectChoiceLine({
    super.key,
    required this.entry,
    required this.line,
    required this.amount,
    required this.ticked,
    required this.onTick,
  });

  final ProjectEntry entry;
  final String line, amount;
  final bool ticked;
  final VoidCallback onTick;

  @override
  Widget build(BuildContext context) {
    final name = projectEntryName(context.l10n, entry);
    return InkWell(
      key: ValueKey('project-choice-line-${entry.id}'),
      // the box beside it is the one stop of the keyboard and of a screen reader
      canRequestFocus: false,
      excludeFromSemantics: true,
      onTap: () {
        TaskSession.maybeOf(context)?.markChanged();
        onTick();
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppCheckbox(
            key: ValueKey('project-choice-${entry.id}'),
            value: ticked,
            semanticLabel: '$name, $amount',
            onChanged: (_) => onTick(),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ProjectChoiceFact(name: name, value: amount),
                  Text(line, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A [name] and its [value] at the end of the line, or under it where the line has no room for both.
class ProjectChoiceFact extends StatelessWidget {
  const ProjectChoiceFact({super.key, required this.name, required this.value, this.strong = false});

  final String name, value;

  /// Drawn as the sum the others lead to.
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final style = strong ? Theme.of(context).textTheme.titleMedium : null;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: AppSpacing.sm,
      children: [Text(name, style: style), Text(value, style: style)],
    );
  }
}

/// One entry that is not offered, with the reason its state gives. One on a draft opens that draft; of one that is not
/// billable it can be said that it is.
class ProjectHeldLine extends StatelessWidget {
  const ProjectHeldLine({
    super.key,
    required this.entry,
    required this.line,
    required this.onOpenDraft,
    required this.onBillable,
  });

  final ProjectEntry entry;
  final String line;
  final VoidCallback onOpenDraft;

  /// Null while it cannot be said.
  final VoidCallback? onBillable;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = entry.state;
    final onDraft = state == ProjectEntryState.inReview;
    return ListTile(
      key: ValueKey('project-held-${entry.id}'),
      contentPadding: EdgeInsets.zero,
      title: Text(projectEntryName(l10n, entry)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(line),
          if (state != null) Text(projectEntryStateText(l10n, state)),
          if (state == ProjectEntryState.notBillable)
            TextButton(
              key: ValueKey('project-held-billable-${entry.id}'),
              onPressed: onBillable,
              child: Text(l10n.projectsBillable),
            ),
        ],
      ),
      trailing: onDraft ? const Icon(Icons.chevron_right) : null,
      onTap: onDraft ? onOpenDraft : null,
    );
  }
}

/// The orders of the project [project] that are invoiced already, each with the way to it, so that the same work is not
/// invoiced twice; or that they could not be read. Nothing, and no read, where the business has no orders or the person
/// may not see them.
class ProjectOrderNotice extends ConsumerWidget {
  const ProjectOrderNotice({super.key, required this.workspaceId, required this.project, required this.onOpen});

  final String workspaceId, project;

  /// Opens the order with this id.
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    if (!ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.salesOrders) ||
        !ref.watch(myPermissionsProvider).contains(WorkspacePermission.issueInvoices)) {
      return const SizedBox.shrink();
    }
    final orders = projectOrdersInvoicedProvider((workspaceId: workspaceId, project: project));
    final read = ref.watch(orders);
    // #4414 kept: a notice beside the choice, with its own retry; it stops nothing
    if (read.hasError) {
      return InlineBanner(
        icon: Icons.cloud_off_outlined,
        severity: InlineBannerSeverity.info,
        text: l10n.projectsChoiceOrdersUnread,
        actionLabel: l10n.commonRetry,
        onAction: () => unawaited(savedTo(ref, const ['customer_orders'])),
        actionKey: const ValueKey('project-choice-orders-retry'),
      );
    }
    return Column(
      children: [
        for (final order in read.value ?? const <CustomerOrderRow>[]) // empty-ok: the notice above said a failure, and one being read says nothing yet
          InlineBanner(
            icon: Icons.info_outline,
            text: l10n.projectsChoiceOrder(order.reference ?? ''),
            actionLabel: l10n.quoteOpenOrder,
            onAction: () => onOpen(order.id),
            actionKey: ValueKey('project-choice-order-${order.id}'),
          ),
      ],
    );
  }
}

/// What the choice comes to, always in sight: [problem] when there is one, the sum before VAT, the service date and
/// whether it lies after today, and the bills of the suppliers with one tick for all of them.
class ProjectChoiceFoot extends StatelessWidget {
  const ProjectChoiceFoot({
    super.key,
    required this.problem,
    required this.total,
    required this.serviceDay,
    required this.servedLater,
    required this.bills,
    required this.withBills,
    required this.onBills,
  });

  /// What is wrong with the choice; null when nothing is.
  final String? problem;

  /// The sum of the ticked lines, as money.
  final String total;

  /// The latest ticked day as `yyyy-mm-dd`; null while nothing is ticked.
  final String? serviceDay;
  final bool servedLater;

  /// One sentence for each bill that would be made; none for a person who does not manage purchases.
  final List<String> bills;

  /// Whether the bills are made with the draft.
  final bool withBills;
  final ValueChanged<bool> onBills;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      key: const ValueKey('project-choice-foot'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (problem case final problem?) FieldProblem(text: problem),
        const SizedBox(height: AppSpacing.xs),
        ProjectChoiceFact(name: l10n.purchaseOrderColumnTotal, value: total, strong: true),
        if (serviceDay case final day?)
          ProjectChoiceFact(name: l10n.standaloneInvoiceServiceDate, value: appFormatOf(context).isoDay(day)),
        if (servedLater) Text(l10n.projectsChoiceServedLater, style: Theme.of(context).textTheme.bodySmall),
        if (bills.isNotEmpty)
          AppCheckbox(
            key: const ValueKey('project-choice-bills'),
            value: withBills,
            title: bills.join('\n'),
            onChanged: onBills,
          ),
      ],
    );
  }
}
