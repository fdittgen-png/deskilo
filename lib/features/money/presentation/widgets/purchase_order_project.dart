// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The project a purchase order is for: what the form holds of it, its field, and the line that names it on the order's
// page. The projects are those a customer's order may name (order_project_choice.dart); only who may read them chooses one,
// and only on a server that keeps it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/order_project_choice.dart';
import '../../domain/purchase_order.dart';
import '../../providers/customer_order_providers.dart';

/// The schema from which a server keeps the project of a purchase order: the number of the migration that brought it.
@visibleForTesting
const int purchaseOrderProjectSince = 1402;

/// Whether the person may read the project book, as the server asks: the book is on, and they may issue invoices.
bool mayReadOrderProjects(WidgetRef ref) => ref.watch(mayReadOrderProjectsProvider);

/// Whether the installation keeps the project of a purchase order; false while that is not known, so none is lost on saving.
bool keepsOrderProject(WidgetRef ref) => (ref.watch(orderServerSchemaProvider) ?? 0) >= purchaseOrderProjectSince;

/// What the form of one order holds of its project.
class PurchaseOrderProject {
  PurchaseOrderProject(this.saved) : id = saved;

  /// The project the stored order names; null for none, and for a new order.
  final String? saved;

  /// The project chosen now; null for none.
  String? id;

  /// What the draft says of it: nothing while the choice is the stored one, so a save never touches what nobody changed.
  ({String? id})? get said => id == saved ? null : (id: id);

  /// Whether there is anything to choose among the [known] projects, or a project named that can be taken off.
  bool asks(List<OrderProjectChoice> known) => id != null || saved != null || known.any((p) => !p.closed);

  /// Whether a project is named that is not among the [known] ones.
  bool isMissing(List<OrderProjectChoice> known) => id != null && !known.any((p) => p.id == id);

  /// Whether [choice] stands in the list: an open project, or a closed one the order names.
  bool offers(OrderProjectChoice choice) => !choice.closed || choice.id == id || choice.id == saved;
}

/// The field "Project" of a purchase order. A closed project is offered to no order; the order that names it keeps it. Not
/// drawn where there is no project to choose, nor for who may not read them. A book that could not be read is said, with
/// the way to read it again.
class PurchaseOrderProjectField extends ConsumerWidget {
  const PurchaseOrderProjectField({required this.project, required this.workspaceId, required this.refresh, super.key});

  final PurchaseOrderProject project;
  final String workspaceId;
  final VoidCallback refresh;

  /// The choice that names no project.
  static const _none = '';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!mayReadOrderProjects(ref) || !keepsOrderProject(ref)) return const SizedBox.shrink();
    final read = ref.watch(orderProjectChoicesProvider(workspaceId));
    final failure = read.error;
    final known = read.value ?? const <OrderProjectChoice>[]; // empty-ok: nothing read is nothing to choose; the field stands only for a project named or a failure
    if (failure == null && !project.asks(known)) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        _picker(context.l10n, known, gone: read.hasValue && project.isMissing(known)),
        if (failure != null) ...[
          const SizedBox(height: AppSpacing.sm),
          ReadFailureBanner(
            error: failure,
            onRetry: () => ref.read(orderProjectsReadAgainProvider)(workspaceId),
            retryKey: const ValueKey('purchase-order-projects-retry'),
          ),
        ],
      ],
    );
  }

  /// The picker over the [known] projects; [gone] says that the book was read and the project named is not in it.
  Widget _picker(AppLocalizations l10n, List<OrderProjectChoice> known, {required bool gone}) {
    final current = project.id;
    final keepsClosed = current == project.saved && known.any((p) => p.closed && p.id == current);
    return AppDropdownField<String>(
      key: const ValueKey('purchase-order-project'),
      fieldKey: 'project',
      label: l10n.projectsKindProject,
      value: current ?? _none,
      items: [
        (_none, l10n.orderProjectNotFor),
        // the project already named stays a choice while the book is read, or after the project went
        if (current != null && project.isMissing(known)) (current, l10n.projectsKindProject),
        for (final p in known)
          if (project.offers(p)) (p.id, p.title),
      ],
      itemKey: (id) => ValueKey('purchase-order-project-${id == _none ? 'none' : id}'),
      helper: gone
          ? l10n.projectsGone
          : keepsClosed
          ? l10n.purchaseOrderProjectClosed
          : null,
      onChanged: (id) {
        project.id = id == _none ? null : id;
        refresh();
      },
    );
  }
}

/// The project of [order] on its page: a link for who may read the projects, else the words that it is for one they do not
/// see, for the server names it to nobody else. Nothing for an order of no project.
class PurchaseOrderProjectLine extends ConsumerWidget {
  const PurchaseOrderProjectLine({required this.order, required this.workspaceId, super.key});

  final PurchaseOrder order;
  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = order.projectId;
    if (id == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final key = ValueKey('purchase-order-project-${order.reference}');
    if (!mayReadOrderProjects(ref)) return Text(l10n.purchaseOrderProjectHidden, key: key);
    // while the title is not known the link stands without it: the project's own page says why it could not be read
    final title = ref.watch(orderProjectChoicesProvider(workspaceId)).value?.where((p) => p.id == id).firstOrNull?.title;
    return TextButton.icon(
      key: key,
      onPressed: () => openRecordFrom(context, Routes.moneyProject(id)),
      icon: const Icon(Icons.folder_open_outlined),
      label: Text(title == null ? l10n.projectsKindProject : l10n.orderProjectLine(title)),
    );
  }
}
