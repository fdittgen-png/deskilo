// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/motion/motion.dart';
import '../../../../core/parties/joined_record_view.dart';
import '../../../../core/settings/directory_windows.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/bar_title.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../money/presentation/widgets/payment_terms_card.dart';
import '../../../plan/providers/floor_plan_providers.dart';
import '../../../reservations/domain/reservation.dart';
import '../../../reservations/presentation/widgets/reservation_detail_sheet.dart';
import '../../../workspace/domain/booking_policies.dart';
import '../../../workspace/domain/member.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/presentation/widgets/member_roles_card.dart';
import '../../../workspace/presentation/widgets/open_conversation.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/directory_status.dart';
import '../../domain/employment_overview.dart';
import '../../domain/member_page_sections.dart';
import '../../providers/directory_providers.dart';
import '../../providers/employment_providers.dart';
import '../../providers/member_absence_seam.dart';
import '../../providers/member_roles_seam.dart';
import '../member_profile_link.dart';
import '../widgets/employment_section.dart';
import '../widgets/member_activity_tiles.dart';
import '../widgets/member_admin_tiles.dart';
import '../widgets/member_contact_card.dart';
import '../widgets/member_header_cards.dart';
import '../widgets/member_money_card.dart';
import '../widgets/member_page_context.dart';
import '../widgets/member_page_skeleton.dart';
import '../widgets/shown_member_name.dart';

/// #825 — ONE page per person (`/member/:id`): who they are and whether
/// they are here, what they have booked, how to reach them, their money
/// position where the viewer may see it — and, for admins, everything
/// that can be changed about them, grouped by topic with the CURRENT
/// value on every row. It replaces two surfaces that never met: the
/// read-only profile sheet of the directory and the flat seventeen-row
/// action sheet of Members & plans.
class MemberPage extends ConsumerWidget {
  const MemberPage({super.key, required this.memberId, this.framed = true});

  final String memberId;

  /// #3618 — false when the page is a tab of the member beside the members'
  /// table: its sections without their own app bar.
  final bool framed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final membersAsync = ref.watch(workspaceMembersProvider);
    final member = membersAsync.settled
        ?.where((m) => m.id == memberId)
        .firstOrNull;
    final names = ref.watch(memberNamesProvider);
    final name = shownMemberName(context, names, memberId);
    if (member == null && !membersAsync.isLoading) {
      final into = ref.watch(joinedRecordsProvider).settled?.intoOf(memberId);
      final body = into != null
          ? JoinedRecordView(
              name: names.settled?[into],
              onOpen: () => openMemberProfile(context, ref, memberId: into),
            )
          : EmptyState(
              icon: Icons.person_off_outlined,
              title: l10n.workspaceGenericError,
            );
      return framed
          ? Scaffold(appBar: untitledPageBar(context), body: body)
          : body;
    }
    // The person and their name are two reads: the page waits for both.
    if (member == null || name == null) {
      return framed
          ? Scaffold(
              appBar: titledPageBar(context, title: const BarTitle.loading()),
              body: const MemberPageSkeleton(),
            )
          : const MemberPageSkeleton();
    }
    return _MemberPageBody(
      member: member,
      name: name,
      framed: framed,
      nameOf: (id) => shownMemberName(context, names, id),
    );
  }
}

class _MemberPageBody extends ConsumerWidget {
  const _MemberPageBody({
    required this.member,
    required this.name,
    required this.framed,
    required this.nameOf,
  });

  final Member member;
  final String name;
  final bool framed;

  /// The name another member is shown under, for whoever wrote a change of the employment.
  final String? Function(String memberId) nameOf;

  /// What the cards decide on, gathered once: who looks, what they may
  /// do, and which features are on. [onWhatsapp] is the account of the
  /// member where they show a number.
  (MemberPageContext, Set<MemberPageSection>) _facts(BuildContext context, WidgetRef ref,
      {required Member? me, required bool isSelf, required String? onWhatsapp}) {
    final l10n = context.l10n;
    final features = ref.watch(enabledFeaturesSyncProvider);
    final perms = ref.watch(myPermissionsProvider);
    final email = ref.watch(memberEmailsProvider).value?[member.id] ?? '';
    final policies =
        ref.watch(bookingPoliciesProvider).value ?? const BookingPolicies();
    final active = member.status == MemberStatus.active;
    final pending = member.status == MemberStatus.pending;
    final canAdmin = me?.canAdminister ?? false;
    final isOwner = me?.actsAsOwner ?? false;
    final whatsappOn = features.contains(WorkspaceFeature.whatsappIntegration);
    final sections = memberPageSections(
      MemberPageFacts(
        isSelf: isSelf,
        viewerIsMember: me != null,
        memberActive: active,
        memberIsKiosk: member.isKiosk,
        memberIsManaged: member.isManaged,
        isOwner: isOwner,
        canAdmin: canAdmin,
        canGiveRoles: perms.contains(WorkspacePermission.manageRoles),
        seesNegotiations:
            perms.contains(WorkspacePermission.manageNegotiations) ||
            perms.contains(WorkspacePermission.viewNegotiations),
        notesOn: features.contains(WorkspaceFeature.memberNotifications),
        negotiationsOn: features.contains(WorkspaceFeature.priceNegotiations),
        rolesOn: features.contains(WorkspaceFeature.roleAssignment),
        paymentTermsOn: features.contains(WorkspaceFeature.memberPaymentTerms),
        seesEmployment: ref.watch(employmentReachProvider(member.id)) != EmploymentReach.none,
        managesAbsences:
            features.contains(WorkspaceFeature.memberAbsences) &&
            perms.contains(WorkspacePermission.manageMembers),
      ),
    );
    final canMessage = sections.contains(MemberPageSection.message);
    final servicesOn = features.contains(WorkspaceFeature.services);
    final reportsOn = features.contains(WorkspaceFeature.memberReports);
    final kioskOn = features.contains(WorkspaceFeature.kioskMode);
    final coOwnerOn = features.contains(WorkspaceFeature.coOwner);
    final levelOn = features.contains(WorkspaceFeature.levelBooking);
    final rolesOn = features.contains(WorkspaceFeature.roleAssignment);
    final negotiationVisible = sections.contains(
      MemberPageSection.negotiation,
    );

    final c = MemberPageContext(
      context: context,
      ref: ref,
      member: member,
      name: name,
      l10n: l10n,
      me: me,
      features: features,
      perms: perms,
      email: email,
      policies: policies,
      isSelf: isSelf,
      active: active,
      pending: pending,
      canAdmin: canAdmin,
      isOwner: isOwner,
      onWhatsapp: whatsappOn && onWhatsapp != null
          ? () => unawaited(WhatsappChat(onWhatsapp, name).open(context, ref))
          : null,
      canMessage: canMessage,
      servicesOn: servicesOn,
      reportsOn: reportsOn,
      kioskOn: kioskOn,
      coOwnerOn: coOwnerOn,
      levelOn: levelOn,
      rolesOn: rolesOn,
      negotiationVisible: negotiationVisible,
    );
    return (c, sections);
  }

  /// #1187 — two equal columns of quick actions; a lone last button
  /// spans both, so the group reads as a group.
  static Widget _actionGrid(List<Widget> quickActions) =>
                LayoutBuilder(
                  key: const ValueKey('member-page-actions'),
                  builder: (context, constraints) {
                    const gap = AppSpacing.sm;
                    final cell = (constraints.maxWidth - gap) / 2;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final (i, action) in quickActions.indexed)
                          SizedBox(
                            key: ValueKey('member-page-cell-$i'),
                            // A lone last button spans both columns rather
                            // than sitting half-width beside nothing.
                            width: i == quickActions.length - 1 && i.isEven
                                ? constraints.maxWidth
                                : cell,
                            child: action,
                          ),
                      ],
                    );
                  },
                );

  static Widget _groupCard(ThemeData theme, String title, List<Widget> tiles) =>
                  Card(
                    margin: const EdgeInsets.only(top: AppSpacing.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(
                            left: AppSpacing.lg,
                            top: AppSpacing.md,
                            right: AppSpacing.lg,
                          ),
                          child: Text(
                            title,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        ...tiles,
                      ],
                    ),
                  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final now = ref.watch(clockProvider).now();
    final me = ref.watch(myMemberProvider).value;
    final isSelf = me?.id == member.id;
    final profile = ref.watch(memberProfilesProvider).value?[member.userId];
    final reservations =
        ref.watch(directoryReservationsProvider).value ?? const <Reservation>[];
    final targets = ref.watch(targetNamesProvider).value ?? const {};
    final windows = ref.watch(directoryWindowsProvider);
    final presence = resolveDirectoryPresence(lastSeenAt: profile?.lastSeenAt, now: now, isSelf: isSelf, onlineWindow: windows.onlineWindow);
    final (:info, :upcoming) = memberBookingsOf(member.id, reservations, now);

    final (c, sections) = _facts(context, ref,
        me: me, isSelf: isSelf, onWhatsapp: profile?.whatsappUri == null ? null : profile?.id);
    final canMessage = c.canMessage;
    final quickActions = memberQuickActions(c);

    // ---- the admin groups: every row carries its CURRENT value.
    final membership = memberMembershipTiles(c);
    final booking = memberBookingTiles(c);
    final billing = memberBillingTiles(c);
    final access = memberAccessTiles(c);
    final groups = <(String, List<Widget>)>[
      (l10n.memberPageGroupMembership, membership),
      (l10n.memberPageGroupBooking, booking),
      (l10n.memberPageGroupBilling, billing),
      (l10n.memberPageGroupAccess, access),
    ].where((g) => g.$2.isNotEmpty).toList();

    final body = _MemberSections(
        sections: [
          _MemberSection(
            'profile',
            l10n.uxProfileSection,
            [
              MemberHeaderCard(
                member: member,
                name: name,
                isSelf: isSelf,
                avatarPath: profile?.avatarPath,
                statusText: profile?.statusText ?? '',
                presence: presence,
                now: now,
              ),
              // #4069 — who they are and their status, then what the
              // reader may do, then the money; the bookings after.
              if (quickActions.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                // #1187 — the actions were a Wrap of buttons each sized to
                // its own label: three rows, three widths, ragged right. Two
                // equal columns instead, and a lone last button spans them,
                // so the group reads as a group.
                _actionGrid(quickActions),
              ],
              // Beside the members' table the money is its own tab.
              if (framed) MemberMoneyCard(memberId: member.id, isSelf: isSelf),
              const SizedBox(height: AppSpacing.md),
              MemberNowCard(
                info: info,
                upcoming: upcoming,
                waiting: ref.watch(waitingBookingIdsProvider),
                targets: targets,
                onOpen: (r) => showReservationDetail(context, ref, r),
                // The calendar, filtered to this member.
                onAll: () => context.go(
                  Uri(
                    path: '/calendar',
                    queryParameters: {'member': member.id},
                  ).toString(),
                ),
              ),
              // Role-gated INSIDE each card, as on the old sheet.
              MemberContactCard(member: member, isSelf: isSelf),
              if (ref.watch(memberRolesSectionProvider) case final roles?) roles(member.workspaceId, member.id),
            ],
          ),
          // #2085 — the one place a member is given a role.
          if (sections.contains(MemberPageSection.roles))
            _MemberSection('roles', l10n.rolesTitle, [
              MemberRolesCard(member: member, name: name),
            ], showHeading: false),
          if (groups.isNotEmpty)
            _MemberSection(
              'manage',
              l10n.memberPageManageHeading,
              [
                for (final (title, tiles) in groups)
                  _groupCard(theme, title, tiles),
              ],
            ),
          if (sections.contains(MemberPageSection.employment))
            _MemberSection('employment', l10n.employmentTitle, [
              EmploymentSection(workspaceId: member.workspaceId, memberId: member.id, nameOf: nameOf),
            ]),
          if (sections.contains(MemberPageSection.absences))
            if (ref.watch(memberAbsenceSectionProvider) case final absences?)
              _MemberSection('absences', l10n.featureMemberAbsencesTitle, [absences(member.workspaceId, member.id, name)]),
          if (sections.contains(MemberPageSection.paymentTerms))
            _MemberSection(
              'payment-terms',
              l10n.paymentTermsTitle,
              [PaymentTermsCard(member: member, isSelf: isSelf)],
              showHeading: false,
            ),
        ],
      );
    if (!framed) return body;
    return Scaffold(
      key: const ValueKey('member-page'),
      appBar: pageBar(
        context,
        title: name,
        actions: [
          if (canMessage)
            IconButton(
              key: const ValueKey('member-page-message'),
              icon: const Icon(Icons.chat_bubble_outline),
              tooltip: l10n.messagesTitle,
              onPressed: () =>
                  openDirectConversation(context, ref, memberId: member.id),
            ),
        ],
      ),
      body: body,
    );
  }

}

class _MemberSection {
  const _MemberSection(this.id, this.title, this.children, {this.showHeading = true});

  final String id;
  final String title;
  final List<Widget> children;
  final bool showHeading;
}

/// The same section shortcuts and reading width as Profile and account.
/// All sections stay mounted so keyboard focus and guide highlights can reach
/// a control below the fold without switching away from the member's form.
class _MemberSections extends StatefulWidget {
  const _MemberSections({required this.sections});

  final List<_MemberSection> sections;

  @override
  State<_MemberSections> createState() => _MemberSectionsState();
}

class _MemberSectionsState extends State<_MemberSections> {
  final _anchors = <String, GlobalKey>{};
  final _focus = <String, FocusNode>{};

  @override
  void dispose() {
    for (final node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _jump(String id) {
    final target = _anchors[id]?.currentContext;
    if (target == null) return;
    _focus[id]?.requestFocus();
    Scrollable.ensureVisible(
      target,
      duration: motionDuration(context, MotionTokens.standard),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: AppSpacing.smAll,
        child: Wrap(
          key: const ValueKey('member-section-navigation'),
          spacing: AppSpacing.xs,
          children: [
            for (final section in widget.sections)
              TextButton(
                key: ValueKey('member-section-${section.id}'),
                onPressed: () => _jump(section.id),
                child: Text(section.title),
              ),
          ],
        ),
      ),
      Expanded(
        child: SingleChildScrollView(
          key: const ValueKey('member-page-sections'),
          padding: const EdgeInsets.only(
            left: AppSpacing.lg,
            right: AppSpacing.lg,
            bottom: AppSpacing.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
            for (final section in widget.sections)
                Focus(
                  key: _anchors.putIfAbsent(section.id, GlobalKey.new),
                  focusNode: _focus.putIfAbsent(
                    section.id,
                    () => FocusNode(skipTraversal: true),
                  ),
                child: section.showHeading
                    ? FormSection(
                        key: ValueKey('member-page-${section.id}'),
                        title: section.title,
                        children: section.children,
                      )
                    : Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: section.children,
                        ),
                      ),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}

/// #887 — takes an unredeemed handover back; the member stays managed.
