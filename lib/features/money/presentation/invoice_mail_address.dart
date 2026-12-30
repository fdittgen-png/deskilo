// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the e-mail address of an invoice's customer is entered: the way there under the line that says it is missing. The
// billing record goes first, as the server reads it, then the profile the business keeps for a member without an account.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../providers/money_workspace_seam.dart';
import 'screens/money_view_data.dart';
import 'standalone/document_buyer.dart' show documentParties;
import 'widgets/billing_customer_opener.dart';

/// The way to the missing address of the customer of [invoice], for whoever may change it: to the record that stays, where
/// the one of the invoice was joined into another. For a customer with an account
/// and no billing record it says that they keep the address themselves; nothing while who they are is not known.
class InvoiceMailAddress extends ConsumerWidget {
  /// Shown only where the server says that there is no address.
  const InvoiceMailAddress({super.key, required this.invoice, required this.onReturn});

  final Invoice invoice;

  /// Called when the person comes back from the record: the address may be there now.
  final VoidCallback onReturn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final read = documentParties(ref, invoice.workspaceId);
    // unread customers say nothing about where this one's address stands
    if (!read.hasValue) return const SizedBox.shrink();
    // the server writes to the record that stays, so an address is entered there
    final joined = ref.watch(joinedRecordsProvider).settled;
    if (joined == null) return const SizedBox.shrink();
    final subjectId = joined.keptOf(invoice.memberId);
    final party = read.requireValue.where((p) => p.subjectId == subjectId).firstOrNull;
    final member = switch (ref.watch(workspaceMembersProvider)) {
      AsyncData(:final value) => value.withCustomers.where((m) => m.id == subjectId).firstOrNull,
      _ => null,
    };
    if (party == null && member == null) return const SizedBox.shrink();
    if (party == null && !member!.isManaged) {
      return Text(
        context.l10n.mailAddressOwnAccount,
        key: const ValueKey('invoice-email-address-theirs'),
      );
    }
    final mayChange = party == null ? MoneyViewData.mayManageMembers(ref) : MoneyViewData.mayManageBillingCustomers(ref);
    if (!mayChange) return const SizedBox.shrink();
    return TextButton(
      key: const ValueKey('invoice-email-address'),
      onPressed: () async {
        await BillingCustomerFlow(
          ref,
          workspaceId: invoice.workspaceId,
        ).openRecord(context, subjectId: subjectId, party: party);
        if (context.mounted) onReturn();
      },
      child: Text(context.l10n.mailAddressEnterAction),
    );
  }
}
