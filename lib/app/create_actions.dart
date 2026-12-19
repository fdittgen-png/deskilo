// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4935 -- what a person may create, declared once: the search window offers
// it as actions (#3610) and the Overview's "New" menu lists it. Each opens its
// own feature's sheet.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/l10n/context_l10n.dart';
import '../features/money/presentation/widgets/invoice_form_sheet.dart';
import '../features/money/presentation/widgets/purchase_dialogs.dart';
import '../features/money/providers/purchase_providers.dart';
import '../features/workspace/domain/invite_uri.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/presentation/widgets/invite_sheet.dart';
import '../features/workspace/providers/overview_new_actions.dart';
import '../features/workspace/providers/workspace_providers.dart';

typedef _F = WorkspaceFeature;
typedef _P = WorkspacePermission;

/// New invoice, New purchase, Invite a member: what this person may create,
/// read through [ref]. [appRef] refreshes what a saved record changes, once
/// its sheet has closed.
List<NewAction> createActions(BuildContext context, WidgetRef ref, {required WidgetRef appRef}) {
  final l10n = context.l10n;
  final features = ref.watch(enabledFeaturesSyncProvider);
  final perms = ref.watch(myPermissionsProvider);
  final workspace = ref.watch(currentWorkspaceProvider).value;
  final wsId = workspace?.id;
  return [
    if (features.contains(_F.invoicing) && perms.contains(_P.issueInvoices))
      NewAction(
        id: 'new-invoice',
        label: l10n.invoiceCreate,
        run: (at) => unawaited(showInvoiceIssueSheet(at, appRef)),
      ),
    if (wsId != null && features.contains(_F.purchases) && perms.contains(_P.managePurchases))
      NewAction(
        id: 'new-purchase',
        label: l10n.searchActionNewPurchase,
        run: (at) async {
          final saved = await showPurchaseBillDialog(at, wsId);
          if ((saved ?? false) && at.mounted) appRef.invalidate(purchasesProvider(wsId));
        },
      ),
    if (workspace != null && perms.any({_P.manageMembers, _P.manageConfiguration}.contains))
      NewAction(
        id: 'invite',
        label: l10n.searchActionInvite,
        run: (at) => unawaited(showInviteSheet(at, workspace: workspace, role: InviteRole.user)),
      ),
  ];
}
