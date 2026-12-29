// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The documents of a project on its page: the newest ones, each a link to its own page, and all of them on request.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/customer_order.dart' show OrderStatus;
import '../../money/domain/purchase.dart' show PurchaseState;
import '../../money/domain/purchase_order.dart' show PurchaseOrderState;
import '../../money/presentation/orders/order_text.dart' show orderStatusLabel;
import '../../money/presentation/widgets/purchase_labels.dart' show purchaseOrderStateLabel, purchaseStateLabel;
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project_document.dart';
import '../providers/project_providers.dart';

/// How many documents stand there before the person asks for all of them.
const _newest = 5;

/// The documents of the project [project] of business [workspaceId], or that they could not be read. A project without
/// any shows nothing.
class ProjectDocumentsPart extends ConsumerStatefulWidget {
  const ProjectDocumentsPart({super.key, required this.workspaceId, required this.project, required this.onOpen});

  final String workspaceId, project;

  /// Opens the page at an address.
  final ValueChanged<String> onOpen;

  @override
  ConsumerState<ProjectDocumentsPart> createState() => _ProjectDocumentsPartState();
}

class _ProjectDocumentsPartState extends ConsumerState<ProjectDocumentsPart> {
  /// Whether the person asked for all of them.
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final provider = projectDocumentsProvider((workspaceId: widget.workspaceId, project: widget.project));
    return AsyncReadBody<ProjectDocuments>.part(
      value: ref.watch(provider),
      onRetry: () => ref.invalidate(provider),
      retryKey: const ValueKey('project-documents-retry'),
      data: (documents) => documents.listed.isEmpty ? const SizedBox.shrink() : _list(context, documents),
    );
  }

  /// The newest of [documents], or all of them.
  Widget _list(BuildContext context, ProjectDocuments documents) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final text = Theme.of(context).textTheme;
    final features = ref.watch(enabledFeaturesSyncProvider), held = ref.watch(myPermissionsProvider);
    final open = _all || documents.count <= _newest;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        key: const ValueKey('project-documents'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.moneySectionDocuments, style: text.titleSmall),
          Text(l10n.projectsAmounts, style: text.bodySmall),
          for (final d in open ? documents.listed : documents.listed.take(_newest))
            _DocumentLine(
              document: d,
              format: format,
              onOpen: switch (_documentPage(d, features: features, held: held)) {
                final page? => () => widget.onOpen(page),
                null => null,
              },
            ),
          if (!open)
            TextButton(
              key: const ValueKey('project-all-documents'),
              onPressed: () => setState(() => _all = true),
              child: Text(l10n.projectsAllDocuments(documents.count)),
            )
          else if (documents.rest > 0)
            Text(l10n.projectsDocumentsRest(documents.rest)),
        ],
      ),
    );
  }
}

/// One document: what it is and its number, then its day, its amount before VAT and where it stands.
class _DocumentLine extends StatelessWidget {
  const _DocumentLine({required this.document, required this.format, required this.onOpen});

  final ProjectDocument document;
  final AppFormat format;

  /// Opens its page; null when the person may not open it.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final kind = _kindText(l10n, document);
    return ListTile(
      key: ValueKey('project-document-${document.id}'),
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(switch (document.number) {
        final number? => l10n.purchaseTitleNumber(kind, number),
        null => kind,
      }),
      subtitle: Text(
        [
          format.dates(DateShape.date).format(DateTime.parse(document.day)),
          if (document.netMinor case final net?) format.moneyIn(document.currency).formatMinor(net),
          ?projectDocumentStateLabel(l10n, document),
        ].join(' · '),
      ),
      trailing: onOpen == null ? null : const Icon(Icons.chevron_right),
      onTap: onOpen,
    );
  }
}

/// What [document] is, in words.
String _kindText(AppLocalizations l10n, ProjectDocument document) => switch (document.kind) {
  ProjectDocumentKind.order => l10n.orderDocName,
  ProjectDocumentKind.invoice => l10n.invoicingColInvoice,
  ProjectDocumentKind.creditNote => l10n.purchasesKindCreditNote,
  ProjectDocumentKind.purchaseOrder => l10n.purchaseBillOrder,
  ProjectDocumentKind.bill => l10n.purchasesKindBill,
  ProjectDocumentKind.unknown => l10n.unknownWireValue(document.kindWire),
};

/// Where [document] stands, in the words its own page has for it; null when nothing is said of it.
@visibleForTesting
String? projectDocumentStateLabel(AppLocalizations l10n, ProjectDocument document) {
  final state = document.state;
  if (state == null) return null;
  return switch (document.kind) {
    ProjectDocumentKind.order => switch (OrderStatus.of(state)) {
      final status? => orderStatusLabel(l10n, status),
      null => l10n.unknownWireValue(state),
    },
    ProjectDocumentKind.invoice || ProjectDocumentKind.creditNote => switch (ProjectInvoiceState.of(state)) {
      ProjectInvoiceState.voided => l10n.invoicingStatusCancelled,
      ProjectInvoiceState.credited => l10n.invoicingStatusCredited,
      ProjectInvoiceState.paid => l10n.invoicingStatusPaidUndated,
      ProjectInvoiceState.partlyPaid => l10n.financesPartlyPaid,
      ProjectInvoiceState.unpaid => l10n.purchaseSettlementUnpaid,
      ProjectInvoiceState.givenUp => l10n.projectDocumentGivenUp,
      ProjectInvoiceState.unknown => l10n.unknownWireValue(state),
    },
    ProjectDocumentKind.purchaseOrder => purchaseOrderStateLabel(l10n, PurchaseOrderState.of(state), wire: state),
    ProjectDocumentKind.bill => purchaseStateLabel(l10n, PurchaseState.of(state), wire: state),
    ProjectDocumentKind.unknown => l10n.unknownWireValue(state),
  };
}

/// The address of the page of [document] for a person with the rights [held] in a business with [features]; null when that
/// page would turn them away. The server lists only what they may read; what they may read need not open here.
String? _documentPage(
  ProjectDocument document, {
  required Set<WorkspaceFeature> features,
  required Set<WorkspacePermission> held,
}) {
  final buys = held.contains(WorkspacePermission.managePurchases) || held.contains(WorkspacePermission.viewFinances);
  final purchases = buys && features.contains(WorkspaceFeature.purchases);
  return switch (document.kind) {
    ProjectDocumentKind.order when features.contains(WorkspaceFeature.salesOrders) => Routes.moneyOrder(document.id),
    ProjectDocumentKind.invoice || ProjectDocumentKind.creditNote when features.contains(WorkspaceFeature.invoicing) =>
      Routes.invoice(document.id),
    ProjectDocumentKind.purchaseOrder when purchases && features.contains(WorkspaceFeature.purchaseOrders) =>
      Routes.purchaseOrder(document.id),
    ProjectDocumentKind.bill when purchases => Routes.purchase(document.id),
    _ => null,
  };
}
