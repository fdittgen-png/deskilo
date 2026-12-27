// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On the page of a member and on the record of a customer: the way to join it with a second record of the same person or
// company, for whoever manages both the members and the customers.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/privacy/recording_providers.dart';
import '../../core/realtime/saved_to.dart';
import '../../core/state/settled_value.dart';
import '../../core/ui/form_kit.dart';
import '../../features/money/domain/billing_customer.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../person_roles/person_roles.dart' show PersonKey;
import 'record_join_task.dart';
import 'record_joining_providers.dart';

/// The joining of the record [who]; [customer] is set on the record of a customer.
class RecordJoiningSection extends ConsumerWidget {
  const RecordJoiningSection({required this.who, this.customer, super.key});

  final PersonKey who;
  final BillingParty? customer;

  /// Joins this record with another one; what shows either of them is read again.
  Future<void> _join(BuildContext context, WidgetRef ref, String name) async {
    final done = await showRecordJoin(context, workspaceId: who.workspaceId, id: who.personId, name: name);
    if (done == null || !context.mounted) return;
    unawaited(savedTo(ref, recordJoinTables));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rights = ref.watch(myPermissionsProvider);
    final on = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.billingCustomers);
    if (!on ||
        !rights.contains(WorkspacePermission.manageMembers) ||
        !rights.contains(WorkspacePermission.manageBillingCustomers) ||
        // names are invented while the app is filmed: nobody is joined by one
        ref.watch(recordingPrivacyProvider)) {
      return const SizedBox.shrink();
    }
    final member = ref.watch(workspaceMembersProvider).settled?.where((m) => m.id == who.personId).firstOrNull;
    // somebody else decides about a person's own record
    final own = ref.watch(myMemberProvider).settled?.id == who.personId;
    if (own || (member?.isKiosk ?? false)) return const SizedBox.shrink();
    final l10n = context.l10n;
    final name = customer?.displayName ?? ref.watch(memberNamesProvider).settled?[who.personId] ?? '';
    return FormSection(
      key: const ValueKey('record-joining'),
      title: l10n.recordJoinHeading,
      children: [
        Text(l10n.recordJoinHint, style: Theme.of(context).textTheme.bodySmall),
        const FormGap.small(),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            key: const ValueKey('record-join-open'),
            onPressed: name.isEmpty ? null : () => unawaited(_join(context, ref, name)),
            icon: const Icon(Icons.merge),
            label: Text(l10n.recordJoinOpen),
          ),
        ),
      ],
    );
  }
}
