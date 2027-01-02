// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Classes: the business's classes of the weeks its timetable makes ahead, to book a place in one. What the address asks for,
// a day or a class, is what the page opens on. The classes themselves: class_offers_board.dart.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:schedule_board/schedule_board.dart' show Day;

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/loading_view.dart';
import '../../money/presentation/widgets/session_holdings_button.dart';
import '../../workspace/presentation/business_board.dart';
import '../../workspace/providers/workspace_providers.dart'
    show currentWorkspaceProvider, enabledFeaturesSyncProvider, myMemberProvider, myPermissionsProvider;
import '../domain/studio_pages.dart';
import 'appointment_book_button.dart';
import 'business_class_desk.dart';
import 'class_offers_board.dart';
import 'session_notices_dialog.dart';

/// The words of the address: the day to open at, and a class or the person's booking of it.
const _dayParam = 'day';
const _sessionParam = 'session';

/// The page a person books on: the classes, where there are any, and where the business gives appointments the way to one
/// as its main action.
class SessionBookingScreen extends ConsumerWidget {
  const SessionBookingScreen({super.key, this.query = const {}});

  final Map<String, String> query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, board = businessBoardOf(ref);
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final memberId = ref.watch(myMemberProvider).value?.id;
    // where the studio's pages show, the page is named as its row: the breadcrumb reads the studio's path
    final studio = studioPagesShown(ref.watch(enabledFeaturesSyncProvider), ref.watch(myPermissionsProvider));
    final appointments = workspace != null && givesAppointments(ref, workspace.id);
    return Scaffold(
      appBar: pageBar(
        context,
        title: studio ? l10n.navBookClass : l10n.sessionBookingTitle,
        actions: [
          IconButton(
            key: const ValueKey('session-booking-calendar'),
            icon: const Icon(Icons.calendar_today_outlined),
            tooltip: l10n.tabCalendar,
            onPressed: () => context.go(Routes.calendar),
          ),
          const SessionHoldingsButton(),
          const SessionNoticesButton(),
          HelpDot(l10n.sessionBookingTitle, anchor: HelpAnchor.sessionBooking),
        ],
      ),
      bottomNavigationBar: appointments ? const AppointmentBookButton() : null,
      body: workspace == null || memberId == null || board == null
          ? const LoadingView()
          : ClassOffersBoard(
              // another person or business starts anew
              key: ValueKey((workspace.id, memberId)),
              desk: BusinessClassDesk((workspaceId: workspace.id, memberId: memberId), board),
              name: workspace.name,
              day: Day.tryParse(query[_dayParam]),
              asked: query[_sessionParam],
              nothing: appointments ? l10n.appointmentChooseOne : null,
            ),
    );
  }
}
