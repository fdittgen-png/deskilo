// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/member.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/presentation/member_labels.dart';
import '../../../workspace/providers/workspace_providers.dart';

/// HOW TO REACH THIS PERSON, and what the workspace knows about them —
/// as much of it as the viewer is allowed to see (#704).
///
/// THE AUDIENCE DECIDES THE CONTENT, and there are three of them:
///
///  * **yourself** — everything, because it is yours;
///  * **an admin** (`manageMembers`) — the e-mail address and the
///    membership facts they administer: since when, what plan share,
///    what the membership status is;
///  * **anyone else** — the opt-in WhatsApp number and nothing more.
///    Member-to-member contact in this app has always been opt-in, and a
///    profile screen is not a reason to widen it.
///
/// The e-mail rule is not invented here: `memberEmails` hands a plain
/// member an empty map and the server agrees, so a non-admin cannot
/// render an address it never received. What this widget adds is the
/// place to put it and the rule about who gets the rest.
class MemberContactCard extends ConsumerWidget {
  const MemberContactCard({
    super.key,
    required this.member,
    required this.isSelf,
  });

  final Member member;
  final bool isSelf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final permissions = ref.watch(myPermissionsProvider);
    final isAdmin =
        permissions.contains(WorkspacePermission.manageMembers);
    final profile = ref.watch(memberProfilesProvider).value?[member.userId];
    // Admin-only at the source: for anybody else this map is empty.
    final email = ref.watch(memberEmailsProvider).value?[member.id] ?? '';
    final phone = profile?.whatsapp ?? '';
    final showOrigin = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.memberOrigin);
    final originLabel = _originLabel(l10n, member.origin);

    final rows = <(IconData, String)>[
      if (email.isNotEmpty) (Icons.mail_outline, email),
      if (phone.isNotEmpty) (Icons.chat_outlined, phone),
      // Membership facts, for the people who administer them. The plan
      // share is what a fee conversation starts from, and it is nowhere
      // else on this sheet. Who has no plan has no such row.
      if ((isSelf || isAdmin) && member.subscriptionPct > 0)
        (
          Icons.pie_chart_outline,
          l10n.memberPlanShare(appFormatOf(context).ratePercent(member.subscriptionPct)),
        ),
      if ((isSelf || isAdmin) && member.status != MemberStatus.active)
        (Icons.pause_circle_outline, _statusLabel(l10n, member.status)),
      // #1110 — how this membership began. Same audience as the other
      // membership facts: the member themselves, and whoever administers
      // members. It is deliberately a plain row among them and not a
      // coloured badge — it is a fact about how somebody arrived, not a
      // rank, and a delegated member is not a lesser one.
      if ((isSelf || isAdmin) && showOrigin && originLabel.isNotEmpty)
        (_originIcon(member.origin), originLabel),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();

    return Column(
      key: const ValueKey('member-contact'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.xxs),
          child: Text(
            l10n.memberContactHeading.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              letterSpacing: 1.1,
            ),
          ),
        ),
        for (final (icon, text) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
            child: Row(children: [
              Icon(icon, size: 16, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: SelectableText(
                  text,
                  maxLines: 1,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ]),
          ),
      ],
    );
  }

  /// The sentence says what HAPPENED, never what somebody is — "Profile
  /// created by an admin", not "Delegated". [MemberOrigin.unknown] is a
  /// row written before 0200, or by a server newer than this build:
  /// there is no honest sentence for it, so it shows nothing.
  String _originLabel(AppLocalizations l10n, MemberOrigin origin) =>
      switch (origin) {
        MemberOrigin.founder =>
          l10n.memberOriginFounder,
        MemberOrigin.invited =>
          l10n.memberOriginInvited,
        MemberOrigin.delegated =>
          l10n.memberOriginDelegated,
        MemberOrigin.guest => l10n.memberOriginGuest,
        MemberOrigin.unknown => '',
      };

  IconData _originIcon(MemberOrigin origin) => switch (origin) {
        MemberOrigin.founder => Icons.flag_outlined,
        MemberOrigin.invited => Icons.mail_outline,
        MemberOrigin.delegated => Icons.badge_outlined,
        MemberOrigin.guest => Icons.confirmation_number_outlined,
        MemberOrigin.unknown => Icons.help_outline,
      };

  /// No chip for the ordinary case: only a status worth noticing shows.
  String _statusLabel(AppLocalizations l10n, MemberStatus status) =>
      status == MemberStatus.active ? '' : memberStatusLabel(l10n, status);
}
