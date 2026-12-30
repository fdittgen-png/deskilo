// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rows of one member's sheet on the members' list: which row stands under which key, and that a tap closes the sheet.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../directory/presentation/member_employment_tile.dart';
import '../../../money/presentation/widgets/negotiation_card.dart';
import '../../domain/member_actions.dart';
import '../../domain/workspace_feature.dart';
import '../member_admin/member_action_look.dart';

/// The rows of one member's sheet; every command runs on the SCREEN's [context].
class MemberSheetTiles {
  /// The rows for the member of [facts], shown as [name].
  const MemberSheetTiles(this.context, this.ref, this.facts, this.name);

  final BuildContext context;
  final WidgetRef ref;
  final MemberActionFacts facts;
  final String name;

  /// Every row the viewer is offered, in the order of the sheet.
  List<Widget> all() => [
    if (offersEmploymentRow(facts)) _employment(),
    for (final action in memberActionsOn(MemberActionSurface.sheet, facts)) _of(action),
  ];

  /// The employment: the way to its section in the member's record, or without dated terms the switch.
  Widget _employment() => facts.on(WorkspaceFeature.employees)
      ? _row('members-action-employment', (
          icon: Icons.work_outline,
          label: context.l10n.employmentTitle,
          run: () => openRecord(context, Routes.members, facts.member.id),
        ))
      : MemberEmploymentTile(member: facts.member.id, editable: facts.isOwner);

  /// The row of [action].
  Widget _of(MemberAction action) =>
      switch ((_keyOf(action), memberActionLook(context, ref, action, member: facts.member, name: name))) {
        (final key?, final look?) => _row(key, look),
        _ => _negotiation(),
      };

  /// The member's own prices, with their own help.
  Widget _negotiation() => Row(
    children: [
      Expanded(
        child: MemberNegotiationTile(memberId: facts.member.id, memberName: name, isOwner: facts.isOwner),
      ),
      HelpDot(context.l10n.helpHintMembersTipNegotiationTopic, anchor: HelpAnchor.membersNegotiation),
    ],
  );

  /// The key the row of [action] stands under: recorded tasks and journeys name the rows by it. Null for the
  /// negotiation, whose tile has its own.
  static String? _keyOf(MemberAction action) => switch (action) {
    MemberAction.agreement => 'members-action-send-agreement',
    MemberAction.message => 'members-action-messages-action',
    MemberAction.approveJoin => 'members-action-approve',
    MemberAction.rejectJoin => 'members-action-reject-join',
    MemberAction.service => 'members-action-consumption-add-for-member',
    MemberAction.subscription => 'members-action-subscription-label',
    MemberAction.negotiation => null,
    MemberAction.overage => 'members-action-overage-policy-label',
    MemberAction.reservationLimit => 'members-action-reservation-limit-label',
    MemberAction.simultaneousLimit => 'members-action-simultaneous-limit-label',
    MemberAction.levelPermission => 'members-action-level-permission-allowed',
    MemberAction.badges => 'members-action-badges-tooltip',
    MemberAction.addRole => 'members-action-roles-add',
    MemberAction.makeAdminOrMember => 'members-action-make-member',
    MemberAction.coOwnerAppoint => 'members-action-co-owner-action',
    MemberAction.coOwnerActivate => 'members-action-co-owner-activate',
    MemberAction.kioskToggle => 'members-action-unmake-kiosk',
    MemberAction.kioskSelfRevert => 'members-action-unmake-kiosk-2',
    MemberAction.pauseOrReactivate => 'members-action-reactivate',
  };

  /// One labeled row: closes the sheet, then runs its command with the screen's context (the sheet's dies with the pop).
  Widget _row(String key, MemberActionLook look) => Builder(
    // the row's own context lives under the sheet's route, so the pop closes the sheet
    builder: (rowContext) => ListTile(
      key: ValueKey(key),
      leading: Icon(look.icon),
      title: Text(look.label),
      onTap: () {
        Navigator.of(rowContext).pop();
        look.run();
      },
    ),
  );
}
