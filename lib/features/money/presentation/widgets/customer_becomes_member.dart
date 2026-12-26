// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On the record of a customer: the way to make them a member, and, once they are one, the line that says so with the way
// to their page.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/feature_sheets.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../domain/billing_customer.dart';
import '../screens/money_view_data.dart';
import 'customer_becomes_member_task.dart';

/// Asks before [customer] becomes a member, and opens their page afterwards. Placed only for who may do it.
class MakeMemberButton extends ConsumerWidget {
  const MakeMemberButton({required this.workspaceId, required this.customer, required this.onEdit, super.key});

  final String workspaceId;
  final BillingParty customer;

  /// Opens the form of the record, where a missing name is given.
  final VoidCallback onEdit;

  /// Opens the question and goes on as it ended: to the member's page, to the form of the record, or back to the record
  /// that was read again.
  Future<void> _ask(BuildContext context, WidgetRef ref) async {
    final end = await showCustomerBecomesMember(context, workspaceId: workspaceId, customer: customer);
    if (!context.mounted) return;
    switch (end) {
      case null:
        return;
      case MakeMemberEnd.edit:
        onEdit();
      case MakeMemberEnd.changed:
        AppSnack.error(context, context.l10n.billingCustomerMemberAlready);
      case MakeMemberEnd.member:
        await _openMember(context, ref);
    }
  }

  /// Opens the page of the new member; when the members cannot be read, that is said and the record stays.
  Future<void> _openMember(BuildContext context, WidgetRef ref) => runGuarded(
    context,
    domain: 'money',
    message: 'page of a new member not opened',
    errorText: context.l10n.billingCustomerMemberPageFailed,
    action: () => MoneyViewData.withMembers(ref, () async {
      if (context.mounted) await openMemberProfile(context, ref, memberId: customer.subjectId);
    }),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) => OutlinedButton.icon(
    key: const ValueKey('billing-customer-make-member'),
    onPressed: () => _ask(context, ref),
    icon: const Icon(Icons.person_add_alt_outlined),
    label: Text(context.l10n.billingCustomerMakeMember),
  );
}

/// Says on a billing record that it belongs to a member, with the way to the page of [memberId] for who may open it.
class CustomerIsMemberNote extends ConsumerWidget {
  const CustomerIsMemberNote({required this.memberId, super.key});

  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        children: [
          Text(l10n.billingCustomerMemberIs, key: const ValueKey('billing-customer-is-member')),
          if (MoneyViewData.mayOpenMembers(ref))
            TextButton(
              key: const ValueKey('billing-customer-member-page'),
              onPressed: () => openMemberProfile(context, ref, memberId: memberId),
              child: Text(l10n.billingCustomerMemberPage),
            ),
        ],
      ),
    );
  }
}
