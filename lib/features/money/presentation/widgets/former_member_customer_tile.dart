// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On the page of somebody who left: that they are still a customer, or the way to keep them as one.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../domain/billing_customer.dart';
import '../../providers/former_member_providers.dart';
import '../../providers/money_workspace_seam.dart';
import '../was_member_text.dart';
import 'former_member_customer_task.dart';

/// The customer somebody who left is or can be, on the page of [memberId]; nothing for a member, for whoever may not keep
/// customers, and for a person who cannot be one.
class FormerMemberCustomerTile extends ConsumerWidget {
  const FormerMemberCustomerTile({required this.workspaceId, required this.memberId, super.key});

  final String workspaceId;
  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // before any read, so that no refused request is made either
    if (!ref.watch(mayKeepFormerMembersProvider)) return const SizedBox.shrink();
    final member = ref.watch(workspaceMembersProvider).settled?.where((m) => m.id == memberId).firstOrNull;
    if (member == null || member.status != MemberStatus.exited || member.isKiosk) return const SizedBox.shrink();
    final who = (workspaceId: workspaceId, memberId: memberId);
    return AsyncReadBody<FormerMemberFacts>.part(
      value: ref.watch(formerMemberFactsProvider(who)),
      retryKey: const ValueKey('former-member-retry'),
      onRetry: () => ref.invalidate(formerMemberFactsProvider(who)),
      data: (facts) => _line(context, ref, facts),
    );
  }

  /// What was read as one line: a customer already, or the way to keep them as one.
  Widget _line(BuildContext context, WidgetRef ref, FormerMemberFacts facts) {
    final already = facts.record == FormerMemberRecord.live;
    if (!facts.possible || !(already || facts.asks)) return const SizedBox.shrink();
    final was = wasMemberText(context, (until: facts.leftOn));
    return ListTile(
      key: ValueKey(already ? 'former-member-customer' : 'former-member-keep'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.receipt_long_outlined),
      title: Text(already ? context.l10n.formerMemberIsCustomer : formerMemberActionText(context, facts)),
      subtitle: was == null ? null : Text(was),
      trailing: already ? null : const Icon(Icons.chevron_right),
      onTap: already ? null : () => _keep(context, ref, facts),
    );
  }

  /// Opens the task that keeps them, under the name the page shows.
  Future<void> _keep(BuildContext context, WidgetRef ref, FormerMemberFacts facts) => showKeepFormerMember(
    context,
    workspaceId: workspaceId,
    memberId: memberId,
    name: ref.read(memberNamesProvider).shownRead(keep: ref.read(keepsShownPeopleProvider)).settled?[memberId] ?? '',
    facts: facts,
  );
}
