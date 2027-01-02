// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3618 — a member at their address `/members/<id>`: beside the members'
// table on a large window, a page otherwise, with tabs: profile (the member
// page's own sections), plan, bookings, invoices and notes. A tab the
// person may not see is not there: invoices for the finance readers and the
// member themself, notes where a note can be sent.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/list_detail_route.dart';
import '../../core/parties/joined_record_view.dart';
import '../../core/state/settled_value.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/clock.dart';
import '../../core/ui/app_tab_bar.dart';
import '../../core/ui/kit/bar_title.dart';
import '../../core/ui/kit/form_scroll.dart';
import '../../core/ui/kit/record_pane_bar.dart';
import '../../features/members/presentation/screens/member_page.dart';
import '../../features/members/presentation/widgets/client_records_tab.dart';
import '../../features/members/presentation/widgets/member_money_card.dart';
import '../../features/members/presentation/widgets/shown_member_name.dart';
import '../../features/plan/providers/floor_plan_providers.dart';
import '../../features/reservations/domain/reservation.dart';
import '../../features/reservations/presentation/getting_started_copy.dart';
import '../../features/reservations/presentation/widgets/reservation_detail_sheet.dart';
import '../../features/workspace/domain/member.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/presentation/widgets/member_note_dialog.dart';
import '../../features/workspace/presentation/widgets/open_conversation.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../feature_sheets_wiring.dart' show clientRecordRightsOf;
import 'member_desk_providers.dart';
import 'member_plan_tab.dart';
import 'members_desk.dart';

/// The member [memberId], with their tabs.
class MemberRecord extends ConsumerWidget {
  const MemberRecord({super.key, required this.memberId, this.onClose});

  final String memberId;

  /// Set when the member stands beside the table: its close button.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final membersAsync = ref.watch(workspaceMembersProvider);
    final member = membersAsync.settled
        ?.where((m) => m.id == memberId)
        .firstOrNull;
    final into = member == null ? ref.watch(joinedRecordsProvider).settled?.intoOf(memberId) : null;
    final me = ref.watch(myMemberProvider).value;
    final rights = membersDeskRights(me, ref.watch(myPermissionsProvider));
    final isSelf = me?.id == memberId;
    final features = ref.watch(enabledFeaturesSyncProvider);
    final name = shownMemberName(context, ref.watch(memberNamesProvider), memberId);
    final notes =
        member != null &&
        !isSelf &&
        features.contains(WorkspaceFeature.memberNotifications) &&
        member.status == MemberStatus.active &&
        !member.isKiosk &&
        !member.isManaged;
    final tabs = <(String, String, Widget)>[
      (
        'profile',
        l.membersTabProfile,
        MemberPage(memberId: memberId, framed: false),
      ),
      if (member != null) ...[
        (
          'plan',
          l.membersTabPlan,
          MemberPlanTab(member: member, rights: rights),
        ),
        ('bookings', l.membersTabBookings, _Bookings(memberId: memberId)),
        if (rights.seesOpen || isSelf)
          (
            'invoices',
            l.customerPageInvoices,
            SingleChildScrollView(
              padding: AppSpacing.lgAll,
              child: MemberMoneyCard(memberId: memberId, isSelf: isSelf),
            ),
          ),
        if (notes)
          ('notes', l.membersTabNotes, _Notes(member: member, name: name ?? '')),
        // #4182 -- the client record, for whoever holds one of its rights; the server decides this customer
        if (clientRecordsShown(
          featureOn: features.contains(WorkspaceFeature.clientRecords),
          held: ref.watch(myPermissionsProvider),
        ))
          (
            'client-record',
            l.membersTabClientRecord,
            ClientRecordsTab(
              workspaceId: member.workspaceId,
              memberId: memberId,
              rights: clientRecordRightsOf(ref, memberId),
            ),
          ),
      ],
    ];
    // #4795 -- the kit's record-pane header
    final bar = titledRecordPaneBar(
      context,
      title: name == null ? const BarTitle.loading() : BarTitle(name),
      onClose: onClose,
      closeKey: const ValueKey('member-close'),
      bottom: AppTabBar.bottom(
        context,
        tabs: [
          for (final (id, label, _) in tabs)
            AppTab(label, key: ValueKey('member-tab-$id')),
        ],
      ),
    );
    // #3891 — the bar then the body, stated: by reading order a body
    // scrolled up would come before the bar its Tab cycle starts with.
    // #4034 — and within the bar, its own order: the page's, which keeps
    // a body scrolled under the bar out of the bar's bands.
    return DefaultTabController(
      length: tabs.length,
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(secondary: PageTraversalPolicy()),
        child: Scaffold(
        key: const ValueKey('member-record'),
        appBar: PreferredSize(
          preferredSize: bar.preferredSize,
          child: FocusTraversalOrder(
            order: const NumericFocusOrder(1),
            child: bar,
          ),
        ),
        // A member the reader cannot read, or none of that id, is said in
        // words; nothing is shown as if it were theirs.
        body: FocusTraversalOrder(
          order: const NumericFocusOrder(2),
          child: into != null
              ? JoinedRecordView(name: ref.watch(memberNamesProvider).settled?[into], onOpen: () => moveToRecord(context, membersPath, into))
              : member == null && !membersAsync.isLoading
              ? Center(
                  child: Text(
                    l.searchRecordUnreadable,
                    key: const ValueKey('search-record-unreadable'),
                  ),
                )
              : TabBarView(children: [for (final (_, _, body) in tabs) body]),
        ),
      ),
    ));
  }
}

/// The member's bookings among those read (this month and the last), the
/// latest first; one opens its detail.
class _Bookings extends ConsumerWidget {
  const _Bookings({required this.memberId});

  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final format = appFormatOf(context);
    final visits = ref.watch(membersVisitsProvider);
    final read = visits.reservations;
    if (read == null) return const SizedBox.shrink();
    final targets =
        ref.watch(targetNamesProvider).value ??
        const {}; // empty-ok: an unread place name shows blank
    final now = ref.watch(clockProvider).now();
    final mine = [
      for (final r in read)
        if (r.memberId == memberId) r,
    ]..sort((a, b) => b.startsAt.compareTo(a.startsAt));
    if (mine.isEmpty) {
      return Center(
        child: Text(
          l.memberBookingsNone(
            format.dates(DateShape.date).format(visits.since),
          ),
          key: const ValueKey('member-bookings-none'),
        ),
      );
    }
    return ListView(
      key: const ValueKey('member-bookings'),
      children: [
        for (final r in mine)
          ListTile(
            key: ValueKey('member-booking-${r.id}'),
            title: Text(r.spaceNameFrom(targets)),
            subtitle: Text(
              [_when(format, r), GettingStartedCopy.bookingState(l, r.status.name)].join(' · '),
            ),
            trailing:
                r.startsAt.isAfter(now) ||
                    r.status == ReservationStatus.cancelled
                ? null
                : const Icon(Icons.check_circle_outline),
            onTap: () => showReservationDetail(context, ref, r),
          ),
      ],
    );
  }
}

/// The day and the hours of [r] on the clock of the business; the last day too where the booking ends on another one.
String _when(AppFormat format, Reservation r) {
  final start = format.wall(r.startsAt), end = format.wall(r.endsAt);
  String day(DateTime at) => format.dates(DateShape.weekdayDate).format(at);
  return DateUtils.isSameDay(start, end)
      ? '${day(start)}, ${format.time(r.startsAt)}–${format.time(r.endsAt)}'
      : '${day(start)}, ${format.time(r.startsAt)} – ${day(end)}, ${format.time(r.endsAt)}';
}

/// Notes with the member: write one, or open the conversation.
class _Notes extends ConsumerWidget {
  const _Notes({required this.member, required this.name});

  final Member member;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    return ListView(
      padding: AppSpacing.lgAll,
      children: [
        ListTile(
          key: const ValueKey('member-notes-write'),
          leading: const Icon(Icons.edit_note),
          title: Text(l.memberNotesWrite),
          onTap: () => showMemberNoteDialog(
            context,
            ref,
            toMemberId: member.id,
            recipientName: name,
          ),
        ),
        ListTile(
          key: const ValueKey('member-notes-conversation'),
          leading: const Icon(Icons.chat_bubble_outline),
          title: Text(l.messagesTitle),
          onTap: () =>
              openDirectConversation(context, ref, memberId: member.id),
        ),
      ],
    );
  }
}
