// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/help/help_hint.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/page_more_menu.dart';
import '../../domain/invite_uri.dart';
import '../../domain/member.dart';
import '../../domain/member_sheet_actions.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/workspace_providers.dart';
import '../widgets/invite_sheet.dart';
import '../widgets/member_note_dialog.dart';
import '../widgets/member_roles_card.dart';
import '../widgets/member_sheet_tiles.dart';
import '../widgets/members_list_table.dart';

/// Owner-only member management: role overview, subscription percentage
/// assignment (#128, ADR 0008), pause/reactivate (spec §7.2).
class MembersScreen extends ConsumerWidget {
  const MembersScreen({
    super.key,
    this.desk,
    this.deskActions = const [],
    this.notice = const SizedBox.shrink(),
  });

  /// What the business has to know about its members, above the list at every
  /// width; nothing while there is nothing to say.
  final Widget notice;

  /// #3618 — what a large window shows instead of the list (the members'
  /// records table), with [deskActions] before the list's own actions.
  final Widget? desk;
  final List<Widget> deskActions;

  Future<void> _memberSheet(
    BuildContext context,
    WidgetRef ref,
    Member member,
    String name,
  ) async {
    final l10n = context.l10n;
    // #763 — one guide topic for the management rows.
    final membersTopic = l10n.helpHintMembersTopic;
    final perms = ref.read(myPermissionsProvider);
    final enabled = ref.read(enabledFeaturesSyncProvider);
    final me = ref.read(myMemberProvider).value;
    // Permission, not literal ownership: active co-owners (0058) get
    // the full owner surface; the self row never offers the
    // reservation limit.
    final isOwner = me?.actsAsOwner ?? false;
    final isSelf = member.id == me?.id;
    // #763 — mirrors MemberNegotiationTile's own gate (#739/#749): the
    // dot beside the self-gating tile must never float alone.
    final negotiationVisible = !isSelf &&
        me != null &&
        enabled.contains(WorkspaceFeature.priceNegotiations) &&
        (isOwner ||
            perms.contains(WorkspacePermission.manageNegotiations) ||
            perms.contains(WorkspacePermission.viewNegotiations));
    final facts = MemberSheetFacts(
      member: member,
      isOwner: isOwner,
      isSelf: isSelf,
      notesOn: enabled.contains(WorkspaceFeature.memberNotifications),
      reportsOn: enabled.contains(WorkspaceFeature.memberReports),
      rolesOn: enabled.contains(WorkspaceFeature.roleAssignment),
      // #2137 — the allowances (0364)
      staff: (me?.canAdminister ?? false) ||
          perms.contains(WorkspacePermission.manageReservations),
      canGiveRoles: canGiveRoles(me, perms),
      mayOperateKiosk: perms.contains(WorkspacePermission.operateKiosk),
      // Consumption entry points follow the services feature (#146).
      servicesOn: enabled.contains(WorkspaceFeature.services),
      levelBookingOn: enabled.contains(WorkspaceFeature.levelBooking),
      kioskOn: enabled.contains(WorkspaceFeature.kioskMode),
      coOwnerOn: enabled.contains(WorkspaceFeature.coOwner),
      employeesOn: enabled.contains(WorkspaceFeature.employees),
      seesEmployment: isSelf ||
          isOwner ||
          perms.contains(WorkspacePermission.viewPay) ||
          perms.contains(WorkspacePermission.managePay),
    );
    final tiles = MemberSheetTiles(
      context,
      ref,
      member,
      name,
      isOwner: isOwner,
      employeesOn: facts.employeesOn,
      negotiationVisible: negotiationVisible,
    );
    final actions = <Widget>[
      for (final action in memberSheetActions(facts)) tiles.of(action),
    ];
    // NEVER a silent no-op (field report: tapping the kiosk row as a
    // non-owner showed nothing at all) — an empty sheet explains itself.
    if (actions.isEmpty) {
      actions.add(
        Padding(
          padding: AppSpacing.lgAll,
          child: Text(
            l10n.memberNoActions,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      );
    }
    // One symbol for the whole sheet; the negotiation row keeps its own.
    actions.insert(
      0,
      Align(
        alignment: AlignmentDirectional.centerEnd,
        child: HelpDot(membersTopic, anchor: HelpAnchor.membersActions),
      ),
    );
    await showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: SheetShell(title: name, children: actions),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final membersAsync = ref.watch(workspaceMembersProvider);
    // The names and addresses are read beside the members, so the rows arrive named.
    ref
      ..watch(memberNamesProvider)
      ..watch(memberEmailsProvider);
    // Admins reach this screen too (0044); owner-only controls gate on
    // ownership in the sheet.
    final me = ref.watch(myMemberProvider).value;
    final features = ref.watch(enabledFeaturesSyncProvider);
    // #3618 — at the desk the members are a records table.
    if (desk case final body?
        when WindowClass.of(context).index >= WindowClass.expanded.index) {
      return Scaffold(
        appBar: pageBar(
          context,
          title: l10n.membersTitle,
          actions: [
            ...deskActions,
            ..._appBarActions(context, ref, me, features, desk: true),
          ],
        ),
        body: Column(children: [notice, Expanded(child: body)]),
      );
    }

    return Scaffold(
      appBar: pageBar(context, title: l10n.membersTitle, actions: _appBarActions(context, ref, me, features)),
      body: AsyncReadBody<List<Member>>(
        value: membersAsync,
        onRetry: () => ref.invalidate(workspaceMembersProvider),
        data: (members) => members.isEmpty
            ? EmptyState(key: const ValueKey('members-empty'),
                icon: Icons.group_outlined, title: l10n.directoryEmpty)
            // #5271 -- the kit's records table: cards on a phone, filtered by party (people, devices, companies).
            : Column(
                children: [
                  // #606 — contextual how-to; gated inside the widget.
                  const HelpHint(HelpHintId.members),
                  notice,
                  Expanded(
                    child: MembersListTable(
                      members: members,
                      // One labeled management surface per member (UX pass): a member opens a sheet of named
                      // actions; #825 — the member PAGE holds the same actions, grouped and with their current
                      // values; the sheet stays for the flag off.
                      onOpen: (member, name) => features.contains(WorkspaceFeature.memberPage)
                          ? context.push(Routes.member(member.id))
                          : _memberSheet(context, ref, member, name),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  /// The bar's entry points (#4795): inviting is the page's one worded action, the others are lines of its More.
  /// Owner-only ones gate on [me]'s permission, not literal ownership: active co-owners (0058) get the full owner
  /// surface.
  List<Widget> _appBarActions(BuildContext context, WidgetRef ref,
      Member? me, Set<WorkspaceFeature> features, {bool desk = false}) {
    final l10n = context.l10n;
    final isOwner = me?.actsAsOwner ?? false;
    final admin = me?.canAdminister ?? false;
    return [
      // Invite entry point (#195): the members list is where owners notice someone is missing. Links to the
      // owner-only workspace ID & QR and billing surfaces — hidden from plain admins.
      if (isOwner)
        pageBarAction(
          key: const ValueKey('members-invite'),
          label: l10n.membersInvite,
          // #3618 — at the desk, the invitation as a short task.
          onPressed: () => switch (ref.read(currentWorkspaceProvider).value) {
            final ws? when desk => showInviteSheet(context, workspace: ws, role: InviteRole.user, asTask: true),
            _ => context.push(Routes.workspaceCode),
          },
        ),
      PageMoreMenu(
        key: const ValueKey('members-more'),
        entries: [
          // Admin broadcast (#456): one note to ALL admins incl. the owner — the server re-checks the sender's rights.
          if (admin && features.contains(WorkspaceFeature.memberNotifications))
            PageMoreEntry(
              key: const ValueKey('members-notify-admins'),
              label: l10n.memberNotifyAllAdmins,
              onSelected: () => showMemberNoteDialog(context, ref, toMemberId: null, recipientName: l10n.memberAllAdmins),
            ),
          // #887 — a member who has no account yet: the admin runs the profile until the person claims it.
          if (admin && features.contains(WorkspaceFeature.managedProfiles))
            PageMoreEntry(
              key: const ValueKey('members-add-managed'),
              label: l10n.managedProfileAdd,
              onSelected: () => context.push(Routes.membersManaged),
            ),
          if (isOwner && features.contains(WorkspaceFeature.moneyTab))
            PageMoreEntry(
              key: const ValueKey('members-billing-title'),
              label: l10n.billingTitle,
              onSelected: () => context.push(Routes.billing),
            ),
        ],
      ),
    ];
  }
}
