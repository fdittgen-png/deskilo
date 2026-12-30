// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 2 -- a member as the members page names them: the avatar their account already uses, the name, and the
// state as a word on its tone (StatusChip), never colour alone. One unit for the desk table's person cell and the
// phone's card, so both say the same three things.
import 'package:flutter/material.dart';

import '../../../../core/text/initials.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/member.dart';
import '../../domain/member_party.dart';
import '../member_labels.dart';
import 'conversation_avatar.dart';
import 'member_party_filter.dart';

/// The tone a member's state is drawn on: active is well, paused waits, pending asks, gone is nothing to act on.
StatusTone _memberStatusTone(MemberStatus status) => switch (status) {
  MemberStatus.active => StatusTone.ok,
  MemberStatus.paused => StatusTone.warn,
  MemberStatus.pending => StatusTone.info,
  MemberStatus.exited || MemberStatus.customer => StatusTone.neutral,
};

/// [member]'s state as a worded chip.
Widget memberStatusChip(AppLocalizations l10n, Member member) => StatusChip(
  key: ValueKey('member-status-${member.id}'),
  label: memberStatusLabel(l10n, member.status),
  tone: _memberStatusTone(member.status),
);

/// The avatar of [member], named [name], at [radius]: their photo when their account has one, else their initial
/// (the workspace's one member avatar, [MemberAvatarByMember]).
class MemberIdentityAvatar extends StatelessWidget {
  const MemberIdentityAvatar({super.key, required this.member, required this.name, this.radius = 12});

  final Member member;
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) => member.isManaged
      // A managed member has no account, so no photo: their initial.
      ? CircleAvatar(radius: radius, child: Text(initialOf(name)))
      : MemberAvatarByMember(memberId: member.id, name: name, radius: radius);
}

/// Avatar, name and worded state in one row: the person cell of the members table.
class MemberIdentityRow extends StatelessWidget {
  const MemberIdentityRow({super.key, required this.member, required this.name, required this.l10n});

  final Member member;
  final String name;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) => Row(
    key: ValueKey('member-identity-${member.id}'),
    spacing: AppSpacing.sm,
    children: [
      MemberIdentityAvatar(member: member, name: name),
      Flexible(child: Text(name, overflow: TextOverflow.ellipsis)),
      // A device or a company says what it is, so it is never read as a person.
      if (memberPartyLabel(l10n, partyOf(member)) case final party?)
        Text(party, key: ValueKey('member-party-${member.id}'), style: Theme.of(context).textTheme.bodySmall),
      memberStatusChip(l10n, member),
    ],
  );
}
