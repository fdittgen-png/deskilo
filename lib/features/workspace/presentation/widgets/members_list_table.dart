// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5271 -- the members below the desk: the kit's records table (#3606), cards on a phone and a table in a window
// narrower than the desk (the person, the plan and the roles; the rest is the member's own page), filtered by party
// (people, devices, companies) with the table's chips. A card is the member's avatar, name, state as a word and the
// facts under the name; a member opens on a tap.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/booking_policies.dart';
import '../../domain/member.dart';
import '../../domain/member_party.dart';
import '../../providers/workspace_providers.dart';
import '../subscription_text.dart';
import 'member_identity.dart';
import 'member_list_chips.dart';
import 'member_party_filter.dart';

/// [members] as the kit's records table; [onOpen] opens a member, with the name the list shows.
class MembersListTable extends ConsumerWidget {
  const MembersListTable({super.key, required this.members, required this.onOpen});

  final List<Member> members;
  final void Function(Member member, String name) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final names = ref.watch(memberNamesProvider).value ?? const <String, String>{}; // empty-ok: an unread name shows blank
    // For the search only, never a word of a row. Non-admin callers get {} from the server.
    final emails = ref.watch(memberEmailsProvider).value ?? const <String, String>{}; // empty-ok: no address to search by
    // #628 -- the workspace default the per-member permission overrides.
    final policies = ref.watch(bookingPoliciesProvider).value ?? const BookingPolicies();
    String name(Member m) => names[m.id] ?? '';
    return RecordsTable<Member>(
      tableId: 'members-list',
      rows: members,
      keyOf: (m) => m.id,
      searchText: (m) => '${name(m)} ${emails[m.id] ?? ''}',
      onOpen: (m) => onOpen(m, name(m)),
      empty: EmptyState(key: const ValueKey('members-empty'), icon: Icons.group_outlined, title: l10n.directoryEmpty),
      initialQuery: const RecordsQuery(sortColumn: 'name'),
      chips: memberPartyChips(l10n),
      columns: [
        RecordColumn(
          id: 'name',
          label: l10n.membersColName,
          flex: 3,
          hideable: false,
          sortKey: (m) => name(m).toLowerCase(),
          cell: (_, m) => MemberIdentityRow(member: m, name: name(m), l10n: l10n),
        ),
        RecordColumn(
          id: 'plan',
          label: l10n.membersColPlan,
          flex: 2,
          sortKey: (m) => m.subscriptionPct,
          // A kiosk is a device, not a paying member: it says so instead of a share.
          cell: (context, m) => Text(
            m.isKiosk ? l10n.memberKioskLabel : subscriptionText(l10n, appFormatOf(context), m.subscriptionPct),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        RecordColumn(
          id: 'roles',
          label: l10n.rolesTitle,
          flex: 2,
          cell: (_, m) => Text(
            _roleWords(l10n, m).join(', '),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
      // A phone's card: the person, then the facts under the name.
      cardBuilder: (context, m) => ListTile(
        key: ValueKey('members-member-kiosk-label-${m.id}'),
        // #4795 -- the avatar the account uses, the name and the state as a word, as the desk's person cell
        leading: MemberIdentityAvatar(member: m, name: name(m), radius: 20),
        title: Text(name(m)),
        subtitle: Wrap(
          spacing: AppSpacing.sm,
          children: [
            ...memberListChips(context, m, policies),
            if (memberPartyLabel(l10n, partyOf(m)) case final party?) Text(party),
            for (final word in _roleWords(l10n, m)) Text(word),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [memberStatusChip(l10n, m), const Icon(Icons.chevron_right)],
        ),
      ),
    );
  }
}

/// The role words of [member]: ownership, co-ownership and administration.
List<String> _roleWords(AppLocalizations l10n, Member member) => [
  if (member.isOwner) l10n.memberRoleOwner,
  if (member.coOwner == CoOwnerStatus.active) l10n.memberCoOwnerChip,
  if (member.coOwner == CoOwnerStatus.passive) l10n.memberCoOwnerPassiveChip,
  if (member.isAdmin && !member.isOwner) l10n.memberRoleAdmin,
];
