// SPDX-License-Identifier: AGPL-3.0-or-later
// #2494 — the membership, management and access rows of the member profile.
// Split out of member_page (was a part file).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/i18n/country_names.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../profile/domain/personal_info.dart';
import '../../../profile/presentation/courtesy_words.dart';
import '../../../workspace/domain/invite_uri.dart';
import '../../../workspace/domain/member.dart';
import '../../../workspace/domain/member_actions.dart';
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/presentation/member_labels.dart';
import '../../../workspace/presentation/widgets/invite_sheet.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../providers/end_membership_seam.dart';
import 'member_page_context.dart';

/// One row of the page's groups: an icon, a title, the current value under it, and the way on.
class MemberManageTile extends StatelessWidget {
  const MemberManageTile({
    super.key,
    required this.tileKey,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
  });

  final Key tileKey;
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    key: tileKey,
    leading: Icon(icon),
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!),
    trailing: const Icon(Icons.chevron_right),
    onTap: onTap,
  );
}

List<Widget> memberMembershipTiles(MemberPageContext c) => <Widget>[
    ..._memberJoinTiles(c),
    ..._memberManagedTiles(c),
    ..._memberStandingTiles(c),
    ..._memberLeavingTiles(c),
    ..._memberCoOwnerTiles(c),
    ..._memberKioskTiles(c),
  ];

/// The row of [action] under [tileKey] with its current value [subtitle]; no row where the page does not offer it.
List<Widget> memberActionRow(MemberPageContext c, MemberAction action, {required Key tileKey, String? subtitle}) => [
  if (c.look(action) case final look?)
    MemberManageTile(tileKey: tileKey, icon: look.icon, title: look.label, subtitle: subtitle, onTap: look.run),
];

/// A pending join request: the administrator approves or rejects it.
List<Widget> _memberJoinTiles(MemberPageContext c) => <Widget>[
  ...memberActionRow(c, MemberAction.approveJoin, tileKey: const ValueKey('member-page-approve')),
  ...memberActionRow(c, MemberAction.rejectJoin, tileKey: const ValueKey('member-page-reject')),
];

/// #887 — the admin runs a managed member's identity and hands the
/// profile over with a bound invitation.
List<Widget> _memberManagedTiles(MemberPageContext c) {
  // Watched whether or not the tiles show, as the group always did.
  final workspace = c.ref.watch(currentWorkspaceProvider).value;
  final context = c.context;
  final ref = c.ref;
  final member = c.member;
  final l10n = c.l10n;
  // a customer has no profile to hand over: "Make a member" on this page gives them one first
  if (!(member.isManaged && c.canAdmin) || member.isOnlyCustomer) return <Widget>[];
  final identity =
      ref.watch(managedIdentityProvider(member.id)).value?.identity ??
      PersonalInfo.empty;
  return <Widget>[
    MemberManageTile(
      tileKey: const ValueKey('member-page-managed-edit'),
      icon: Icons.contact_mail_outlined,
      title: l10n.managedProfileEdit,
      // #915 — the address comes from BEHIND the rule, and asking
      // for it is written down. An admin the rule does not name sees
      // the name on the tile and nothing under it.
      subtitle: identity
          .postalBlock(
            workspaceCountry: workspace?.countryCode ?? '',
            // #912 — the title the person asked for, in the reader's
            // language, exactly as the document will print it.
            courtesyWord: courtesyWord(l10n, identity.courtesy),
            countryName: (code) => localizedCountryName(l10n, code),
          )
          .replaceAll('\n', ', '),
      onTap: () => context.push(Routes.membersManagedFor(member.id)),
    ),
    if (workspace != null)
      MemberManageTile(
        tileKey: const ValueKey('member-page-hand-over'),
        icon: Icons.qr_code_2_outlined,
        title: l10n.managedProfileHandOver,
        subtitle: l10n.managedProfileHandOverHint,
        onTap: () => showInviteSheet(
          context,
          workspace: workspace,
          role: InviteRole.user,
          memberId: member.id,
          identity: member.managedIdentity,
        ),
      ),
    MemberManageTile(
      tileKey: const ValueKey('member-page-revoke-handover'),
      icon: Icons.link_off_outlined,
      title: l10n.managedProfileRevoke,
      onTap: () => _revokeMemberHandover(context, ref, member),
    ),
  ];
}

/// Whoever manages the members pauses or reactivates this one; without role assignment, the owner makes them an
/// administrator or a member again.
List<Widget> _memberStandingTiles(MemberPageContext c) => <Widget>[
  ...memberActionRow(
    c,
    MemberAction.pauseOrReactivate,
    tileKey: const ValueKey('member-page-pause'),
    subtitle: memberStatusLabel(c.l10n, c.member.status),
  ),
  ...memberActionRow(
    c,
    MemberAction.makeAdminOrMember,
    tileKey: const ValueKey('member-page-role'),
    subtitle: c.member.isAdmin ? c.l10n.memberRoleAdmin : c.l10n.memberRoleMember,
  ),
];

/// Ends the membership, for whoever manages the members: an owner hands the space over first, and nobody ends their own
/// here. A terminal is no person, and who left or waits to be let in has no membership to end.
List<Widget> _memberLeavingTiles(MemberPageContext c) {
  final open = c.ref.watch(endMembershipOpenerProvider);
  return <Widget>[
    if (open != null &&
        c.facts.may(WorkspacePermission.manageMembers) &&
        !c.isSelf &&
        !c.member.isOwner &&
        !c.member.isKiosk &&
        (c.active || c.member.status == MemberStatus.paused))
      MemberManageTile(
        tileKey: const ValueKey('member-page-end-membership'),
        icon: Icons.logout_outlined,
        title: c.l10n.endMembership,
        subtitle: c.l10n.endMembershipRow,
        onTap: () => open(c.context, workspaceId: c.member.workspaceId, memberId: c.member.id, name: c.name),
      ),
  ];
}

/// The owner names or activates a co-owner.
List<Widget> _memberCoOwnerTiles(MemberPageContext c) => <Widget>[
  ...memberActionRow(
    c,
    MemberAction.coOwnerAppoint,
    tileKey: const ValueKey('member-page-coowner'),
    subtitle: switch (c.member.coOwner) {
      CoOwnerStatus.active => c.l10n.memberCoOwnerChip,
      CoOwnerStatus.passive => c.l10n.memberCoOwnerPassiveChip,
      CoOwnerStatus.none => c.l10n.memberPageNone,
    },
  ),
  ...memberActionRow(c, MemberAction.coOwnerActivate, tileKey: const ValueKey('member-page-coowner-activate')),
];

/// The member as a kiosk: an operator makes or unmakes one, and a kiosk
/// reverts itself.
List<Widget> _memberKioskTiles(MemberPageContext c) => <Widget>[
  ...memberActionRow(c, MemberAction.kioskToggle, tileKey: const ValueKey('member-page-kiosk')),
  ...memberActionRow(c, MemberAction.kioskSelfRevert, tileKey: const ValueKey('member-page-kiosk-self')),
];

/// How the member gets in: their badges.
List<Widget> memberAccessTiles(MemberPageContext c) =>
    memberActionRow(c, MemberAction.badges, tileKey: const ValueKey('member-page-badges'));

/// Takes an open handover of [member] back; the profile stays managed.
Future<void> _revokeMemberHandover(
  BuildContext context,
  WidgetRef ref,
  Member member,
) async {
  final l10n = context.l10n;
  final ok = await runGuarded(
    context,
    domain: 'workspace',
    message: 'revoke handover failed',
    errorText: l10n.workspaceGenericError,
    action: () =>
        ref.read(workspaceRepositoryProvider).revokeHandover(member.id),
  );
  if (!ok || !context.mounted) return;
  AppSnack.success(context, l10n.managedProfileRevoked);
}
