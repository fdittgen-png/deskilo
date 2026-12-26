// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Address and tax details" on a customer of the studio's desk. It opens the form the record already has: the billing
// record of a customer, or the profile the business keeps for a client without an account. A person with an account keeps
// both themselves, which one sentence says. The studio does not import the money or the members: the app puts this in.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/l10n/context_l10n.dart';
import '../core/navigation/routes.dart';
import '../features/money/domain/billing_customer.dart';
import '../features/money/presentation/standalone/document_buyer.dart' show documentParties;
import '../features/money/presentation/widgets/billing_customer_opener.dart';
import '../features/sessions/domain/session_desk_customers.dart';
import '../features/workspace/domain/member.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// The entry to the address and the tax number of [customer], for whoever the server lets save them; nothing for anybody
/// else.
class SessionCustomerDetails extends ConsumerWidget {
  const SessionCustomerDetails({required this.workspaceId, required this.customer, required this.onSaved, super.key});

  final String workspaceId;
  final DeskCustomer customer;

  /// Called once the form was left with something that may have changed the name.
  final VoidCallback onSaved;

  /// The billing record [customer] is invoiced from, when the reader may change it.
  BillingParty? _record(WidgetRef ref) {
    if (!ref.watch(mayManageBillingCustomersProvider)) return null;
    final read = documentParties(ref, workspaceId);
    if (!read.hasValue) return null;
    return read.requireValue
        .where((p) => p.subjectId == customer.memberId && p.isCustomerOnly && !p.archived)
        .firstOrNull;
  }

  /// Whether the reader may save the profile the business keeps for [customer]: they run the members, and the profile, which
  /// can name its own keepers, does not refuse them.
  bool _keepsProfile(WidgetRef ref, {required bool runsMembers}) {
    if (!runsMembers || !ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.managedProfiles)) return false;
    final members = ref.watch(workspaceMembersProvider).value ?? const <Member>[]; // empty-ok: no entry before the read
    final kept = members.any(
      (m) =>
          m.id == customer.memberId &&
          m.isManaged &&
          (m.status == MemberStatus.active || m.status == MemberStatus.paused),
    );
    if (!kept) return false;
    final read = ref.watch(managedIdentityProvider(customer.memberId));
    return read.hasValue && !read.requireValue.refused;
  }

  /// Opens the billing record and tells the desk when it was saved.
  Future<void> _openRecord(BuildContext context, WidgetRef ref, BillingParty record) async {
    final saved = await BillingCustomerFlow(ref, workspaceId: workspaceId).edit(context, existing: record);
    if (saved != null && context.mounted) onSaved();
  }

  /// Opens the profile's own page; it does not say whether it saved, so the desk reads again in any case.
  Future<void> _openProfile(BuildContext context) async {
    await context.push<void>(Routes.membersManagedFor(customer.memberId));
    if (context.mounted) onSaved();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final runsMembers = ref.watch(myMemberProvider).value?.canAdminister ?? false;
    if (customer.hasAccount) {
      if (!runsMembers && !ref.watch(mayManageBillingCustomersProvider)) return const SizedBox.shrink();
      return ListTile(
        key: const ValueKey('desk-customer-details-own'),
        leading: const Icon(Icons.contact_mail_outlined),
        title: Text(l10n.deskCustomerDetailsOwn),
      );
    }
    final record = _record(ref);
    if (record == null && !_keepsProfile(ref, runsMembers: runsMembers)) return const SizedBox.shrink();
    return ListTile(
      key: const ValueKey('desk-customer-details'),
      leading: const Icon(Icons.contact_mail_outlined),
      title: Text(l10n.deskCustomerDetails),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => unawaited(record == null ? _openProfile(context) : _openRecord(context, ref, record)),
    );
  }
}
