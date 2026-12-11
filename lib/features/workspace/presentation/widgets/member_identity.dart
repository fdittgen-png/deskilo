// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 2 -- a member as the members page names them: the avatar their account already uses, the name, and the
// state as a word on its tone (StatusChip), never colour alone. One unit for the desk table's person cell and the
// phone's card, so both say the same three things.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/text/initials.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../profile/presentation/widgets/member_avatar.dart';
import '../../domain/member.dart';
import '../../providers/workspace_providers.dart';
import '../member_labels.dart';

/// The tone a member's state is drawn on: active is well, paused waits, pending asks, gone is nothing to act on.
StatusTone memberStatusTone(MemberStatus status) => switch (status) {
  MemberStatus.active => StatusTone.ok,
  MemberStatus.paused => StatusTone.warn,
  MemberStatus.pending => StatusTone.info,
  MemberStatus.exited => StatusTone.neutral,
};

/// [member]'s state as a worded chip.
Widget memberStatusChip(AppLocalizations l10n, Member member) => StatusChip(
  key: ValueKey('member-status-${member.id}'),
  label: memberStatusLabel(l10n, member.status),
  tone: memberStatusTone(member.status),
);

/// The avatar of [member], named [name], at [radius]: their photo when their account has one, else their initial.
class MemberIdentityAvatar extends ConsumerWidget {
  const MemberIdentityAvatar({super.key, required this.member, required this.name, this.radius = 12});

  final Member member;
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A managed member has no account, so no photo: their initial.
    if (member.isManaged) return CircleAvatar(radius: radius, child: Text(initialOf(name)));
    final profiles = ref.watch(memberProfilesProvider).value ?? const {}; // empty-ok: no photo read, the initial stands
    return MemberAvatar(
      userId: member.userId,
      name: name,
      hasAvatar: profiles[member.userId]?.hasAvatar ?? false,
      radius: radius,
    );
  }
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
      memberStatusChip(l10n, member),
    ],
  );
}
