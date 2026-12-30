// SPDX-License-Identifier: AGPL-3.0-or-later
// #2494 — what the member profile's tiles read, gathered once by the page.
// Split out of member_page (was a part file).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/links/open_outside.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/booking_policies.dart';
import '../../../workspace/domain/member.dart';
import '../../../workspace/domain/member_actions.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/presentation/member_admin/member_action_look.dart';

/// What the page's tiles read, gathered once by the page's build.
class MemberPageContext {
  MemberPageContext({
    required this.context,
    required this.ref,
    required this.facts,
    required this.name,
    required this.l10n,
    required this.email,
    required this.policies,
    required this.onWhatsapp,
  }) : _offered = {...memberActionsOn(MemberActionSurface.page, facts)};

  final BuildContext context;
  final WidgetRef ref;

  /// Who looks at whom, with which rights and switches: the same facts the sheet of the members' list decides on.
  final MemberActionFacts facts;
  final String name;
  final AppLocalizations l10n;
  final String email;
  final BookingPolicies policies;

  /// Goes on in WhatsApp with the member; null without a number, or where the business switched WhatsApp off.
  final VoidCallback? onWhatsapp;
  final Set<MemberAction> _offered;

  Member get member => facts.member;
  Set<WorkspaceFeature> get features => facts.features;
  Set<WorkspacePermission> get perms => facts.rights;
  bool get isSelf => facts.isSelf;
  bool get active => facts.active;
  bool get canAdmin => facts.administers;
  bool get isOwner => facts.isOwner;

  /// Whether the page offers [action].
  bool offers(MemberAction action) => _offered.contains(action);

  /// The icon, the words and the command of [action]; null where the page does not offer it.
  MemberActionLook? look(MemberAction action) =>
      offers(action) ? memberActionLook(context, ref, action, member: member, name: name) : null;

  /// Opens [uri] with the platform; a refusal is traced without the address, and told.
  Future<void> launch(Uri uri) => openOutside(context, ref, uri, domain: 'members');
}
