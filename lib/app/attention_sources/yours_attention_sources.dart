// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Yours" on What needs you: the person's own work in this business, read
// where the screen that does it reads it. A class place offered to them, a
// booking whose answer this device lost, their documents of this business
// still to pay, and the message requests waiting for their answer. Built
// here, where the features are composed, so that neither the sessions, the
// reservations, money, the directory nor the workspace imports another for it
// (attention_wiring.dart registers them).
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;

import '../../core/navigation/routes.dart';
import '../../core/time/clock.dart';
import '../../features/directory/providers/blocks_providers.dart';
import '../../features/me/providers/personal_shell_providers.dart';
import '../../features/money/presentation/my_finances_route.dart';
import '../../features/money/providers/finance_overview_provider.dart';
import '../../features/reservations/providers/reservation_providers.dart';
import '../../features/sessions/domain/session_booking.dart'
    show SessionBookingState;
import '../../features/sessions/providers/session_booking_providers.dart';
import '../../features/workspace/domain/attention.dart';
import '../../features/workspace/domain/waiting_figures.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/attention_sources.dart';
import '../../features/workspace/providers/figured_attention_source.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../routes/me_adapters.dart' show personalShellAddressOf;

/// The person's own sources, in the order lib/app registers them.
final yoursAttentionSources = [
  _placeOffersAttention,
  _lostBookingsAttention,
  _myDocumentsAttention,
  _messageRequestsAttention,
];

/// Where a personal page lives now: [legacy] itself, or, while the personal
/// shell is on, the address the shell keeps it at. A line names the page's
/// own address, so a tap never passes through a redirect. Watched before
/// any await, as every watch of a source should be.
String _personalAddress(Ref ref, String legacy) =>
    ref.watch(personalShellEnabledProvider)
    ? personalShellAddressOf(Uri.parse(legacy)) ?? legacy
    : legacy;

/// The class places this business offers me from its waiting lists, while
/// each offer holds: what the classes page shows as "take before" on my own
/// bookings, read from the same bookings it reads. The rule is the one Me
/// keeps for its waiting places: an offer counts only until it lapses. Due
/// on the first offer to lapse; an offer carries no time it was made, so the
/// line says no age.
///
/// Whoever may book a class may take one, which is who the classes page
/// lets in.
final _placeOffersAttention = figuredAttentionSource(
  id: 'placeOffers',
  features: const [WorkspaceFeature.sessions],
  permissions: const {WorkspacePermission.makeReservations},
  reads: [myMemberProvider, memberSessionBookingsProvider],
  lapses: true,
  // The bookings are read up to 1,000: above that the server's figure is the right one.
  single: (ref, workspaceId) async {
    final now = ref.watch(clockProvider).now();
    final member = await ref.watch(myMemberProvider.future);
    if (member == null) return WaitingFigure.none;
    final bookings = await ref.watch(
      memberSessionBookingsProvider((workspaceId: workspaceId, memberId: member.id)).future,
    );
    final until = [
      for (final b in bookings)
        if (b.state == SessionBookingState.offered && (b.offeredUntil?.isAfter(now) ?? false)) b.offeredUntil,
    ];
    return WaitingFigure(count: until.length, due: oldestOf(until));
  },
  lines: (_) => (figure) => [
    if (figure.count > 0)
      Attention(
        kind: AttentionKind.yours,
        subject: 'placeOffers',
        action: AttentionAction.takeOfferedPlaces,
        count: figure.count,
        route: Routes.sessionBooking,
        dueOn: figure.due,
      ),
  ],
);

/// The bookings this device sent in this business whose answer it never
/// read (a lost connection, a restart): the list the booking hub's banner
/// reads, which opens the recovery sheet that asks the server. The line
/// opens that hub, as old as the oldest booking sent.
///
/// The recovery is a sheet with no address of its own, so the line leads to
/// the page that offers it rather than to nowhere.
final _lostBookingsAttention = AttentionSource(
  id: 'lostBookings',
  feature: WorkspaceFeature.placeBooking,
  permissions: const {WorkspacePermission.makeReservations},
  reads: [unresolvedBookingIntentsProvider],
  lines: (ref) async {
    final lost = await ref.watch(unresolvedBookingIntentsProvider.future);
    if (lost.isEmpty) return const [];
    return [
      Attention(
        kind: AttentionKind.yours,
        subject: 'lostBookings',
        action: AttentionAction.checkLostBookings,
        count: lost.length,
        route: Routes.reserve,
        waitingSince: oldestOf([for (final b in lost) b.createdAt]),
      ),
    ];
  },
);

/// My documents of this business still to pay: what Me's Needs attention
/// lists for this business, read from the same documents and counted by the
/// same rule (production documents only, never a credit note nor what waits
/// for confirmation). The line opens My finances narrowed to this business,
/// as Me's own row does; it is due on the earliest due day, so documents
/// past it come first among the person's own lines.
///
/// Every member keeps their own documents, whatever their role, so no
/// permission is asked; My finances asks none either.
final _myDocumentsAttention = AttentionSource(
  id: 'myDocuments',
  reads: [financeOverviewProvider],
  lines: (ref) async {
    // Which business this is, and which spaces are for tests, read before
    // the first await.
    final here = ref.watch(financeCurrentTargetProvider)?.financeKey;
    final devIds = ref.watch(financeDevelopmentWorkspaceIdsProvider);
    final route = _personalAddress(ref, myFinancesRoute(workspaceId: here));
    final read = await ref.watch(financeOverviewProvider.future);
    if (here == null) return const [];
    final owed = [
      for (final d in read.production(devIds).payable)
        if (d.networkId == here) d,
    ];
    if (owed.isEmpty) return const [];
    return [
      Attention(
        kind: AttentionKind.yours,
        subject: 'myDocuments',
        action: AttentionAction.payMyDocuments,
        count: owed.length,
        route: route,
        waitingSince: oldestOf([for (final d in owed) d.issuedAt]),
        dueOn: oldestOf([for (final d in owed) d.dueOn]),
      ),
    ];
  },
);

/// The first messages of people outside my reach, waiting for me to accept
/// or ignore them: the requests Me's Messages shows above the conversations.
/// A request carries no time it was sent, so the line says no age. Every
/// member answers their own, so no permission is asked.
final _messageRequestsAttention = AttentionSource(
  id: 'messageRequests',
  reads: [messageRequestsProvider],
  lines: (ref) async {
    final route = _personalAddress(ref, '${Routes.me}?tab=messages');
    final requests = await ref.watch(messageRequestsProvider.future);
    if (requests.isEmpty) return const [];
    return [
      Attention(
        kind: AttentionKind.yours,
        subject: 'messageRequests',
        action: AttentionAction.answerMessageRequests,
        count: requests.length,
        route: route,
      ),
    ];
  },
);
