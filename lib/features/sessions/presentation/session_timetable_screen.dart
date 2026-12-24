// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Master data › Timetable: the weekly classes, on the board of a week that stands for every week, and beside it the way to
// the dates they make. Whoever manages the services works here.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/loading_view.dart';
import '../../workspace/presentation/business_board.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider;
import 'class_directory_panel.dart';
import 'session_timetable_board.dart';

class SessionTimetableScreen extends ConsumerWidget {
  const SessionTimetableScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, board = businessBoardOf(ref);
    final business = ref.watch(currentWorkspaceProvider.select((read) => read.value?.id));
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.sessionTimetableTitle,
        actions: [
          IconButton(
            key: const ValueKey('session-timetable-calendar'),
            icon: const Icon(Icons.calendar_month),
            tooltip: l10n.sessionTimetableOpenCalendar,
            onPressed: () => context.go(Routes.calendarSessions),
          ),
          if (business != null) ClassDirectoryButton(workspace: business),
          HelpDot(l10n.sessionTimetableTitle, anchor: HelpAnchor.sessionTimetable),
        ],
      ),
      body: business == null || board == null
          ? const LoadingView()
          : SessionTimetableBoard(key: ValueKey(business), workspaceId: business, board: board),
    );
  }
}
