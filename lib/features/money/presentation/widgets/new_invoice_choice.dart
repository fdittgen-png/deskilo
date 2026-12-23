// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What "New invoice" opens: an invoice for goods or services, or the bill of a member's month. Only what the business can
// use is asked about; with one possibility it opens at once.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/features/enabled_feature_keys.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../workspace/domain/member.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../providers/billing_customer_names.dart';
import '../../providers/billing_customer_providers.dart';
import 'invoice_form_sheet.dart';

/// The two kinds of a new invoice.
enum _NewInvoice { goodsOrServices, memberMonth }

/// Starts a new invoice from [context]: asks which kind where the business can use both.
Future<void> showNewInvoice(BuildContext context, WidgetRef ref) async {
  final itemised = featureOn(ref.read(enabledFeatureKeysProvider), 'standaloneInvoicing', byDefault: false);
  if (!itemised) return showInvoiceIssueSheet(context, ref);
  final months = await _billsMonths(ref);
  if (!context.mounted) return;
  final chosen = months
      ? await showAppDialog<_NewInvoice>(context: context, builder: (_) => const _NewInvoiceChoice())
      : _NewInvoice.goodsOrServices;
  if (!context.mounted) return;
  switch (chosen) {
    case _NewInvoice.goodsOrServices:
      context.go(Routes.invoicingStandaloneNew);
    case _NewInvoice.memberMonth:
      await showInvoiceIssueSheet(context, ref);
    case null:
      break;
  }
}

/// Whether the business has a member whose month could be billed: somebody active besides the person asking and the
/// customers it only invoices. When that cannot be read, the bill stays offered.
Future<bool> _billsMonths(WidgetRef ref) async {
  try {
    final workspace = ref.read(currentWorkspaceProvider).settled;
    if (workspace == null) return true;
    final me = ref.read(myMemberProvider).settled?.id;
    final readable = ref.read(billingCustomersReadableProvider);
    final customers = ref.read(billingCustomerRepositoryProvider);
    final members = await ref.read(workspaceMembersProvider.future);
    final invoiced = readable
        // a member may have a billing identity too, and keeps its months
        ? {
            for (final party in await customers.fetch(workspace.id, includeOneTime: true))
              if (party.isCustomerOnly) party.subjectId,
          }
        : const <String>{};
    return members.any(
      (m) => m.status == MemberStatus.active && !m.isKiosk && m.id != me && !invoiced.contains(m.id),
    );
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'who can be billed a month could not be read', error: e, stackTrace: st);
    return true;
  }
}

/// The two kinds of a new invoice, the itemised one first; it closes with the one chosen.
class _NewInvoiceChoice extends StatelessWidget {
  const _NewInvoiceChoice() : super(key: const ValueKey('new-invoice-choice'));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SimpleDialog(
      title: Text(l10n.invoiceCreate),
      children: [
        ListTile(
          key: const ValueKey('new-invoice-goods'),
          leading: const Icon(Icons.edit_note),
          title: Text(l10n.invoiceNewGoodsOrServices),
          onTap: () => Navigator.of(context).pop(_NewInvoice.goodsOrServices),
        ),
        ListTile(
          key: const ValueKey('new-invoice-month'),
          leading: const Icon(Icons.calendar_month_outlined),
          title: Text(l10n.invoiceNewMemberMonth),
          onTap: () => Navigator.of(context).pop(_NewInvoice.memberMonth),
        ),
      ],
    );
  }
}
