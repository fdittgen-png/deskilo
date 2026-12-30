// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4373 (CS11) -- what the server answered when the offline sales were sent: how many it took, each one it refused with its reason
// (its cash stays in the drawer count), the numbers it finds missing, and, when it refused the whole send because the session was
// closed (DKL12), that the sales stay on the device for a manager.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/open_modal.dart';
import '../../workspace/providers/workspace_clock_providers.dart' show businessHadDateProvider;
import '../domain/till_offline_sync.dart';
import 'till_offline_mode.dart';
import 'till_text.dart';

/// Says the answer of a send; completes when it has been read.
Future<void> showOfflineReport(BuildContext context, OfflineReport report) => showAppDialog<void>(
  context: context,
  builder: (c) => AlertDialog(
    key: const ValueKey('till-offline-report'),
    scrollable: true,
    title: Text(c.l10n.tillOfflineReportTitle),
    content: _OfflineReportBody(report: report),
    actions: [
      TextButton(key: const ValueKey('till-offline-report-ok'), onPressed: () => Navigator.of(c).pop(), child: Text(MaterialLocalizations.of(c).okButtonLabel)),
    ],
  ),
);

/// The words of the answer, one line each; #4941 -- session by session when more than one session was sent, each under when it
/// went offline, so two sales 1 and two lists of missing numbers are never mixed.
class _OfflineReportBody extends StatelessWidget {
  const _OfflineReportBody({required this.report});

  final OfflineReport report;

  @override
  Widget build(BuildContext context) {
    final sessions = report.sessions;
    if (sessions.length == 1) return _SessionLines(session: sessions.single);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < sessions.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpacing.md),
          _SessionLines(key: ValueKey('till-offline-session-$i'), session: sessions[i], titled: true),
        ],
      ],
    );
  }
}

/// What came of one session's send.
class _SessionLines extends ConsumerWidget {
  const _SessionLines({super.key, required this.session, this.titled = false});

  final OfflineSessionSync session;
  final bool titled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, dated = ref.watch(businessHadDateProvider);
    final failure = session.failure;
    final since = session.offlineSince;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (titled && since != null)
          Text(l10n.tillOfflineReportSession(appFormatOf(context).dateTime(since)), key: const ValueKey('till-offline-session-title'), style: Theme.of(context).textTheme.titleSmall),
        if (session.acceptedCount > 0) Text(l10n.tillOfflineReportAccepted(session.acceptedCount), key: const ValueKey('till-offline-accepted')),
        for (final r in session.refused) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.tillOfflineReportRefused(r.seq, tillOfflineReasonText(l10n, r.refusal, dated: dated)), key: ValueKey('till-offline-refused-${r.seq}')),
        ],
        if (session.gaps.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.tillOfflineGaps(session.gaps.join(', ')), key: const ValueKey('till-offline-gaps')),
        ],
        if (failure != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            refusalCodeOf(failure).code == DkCode.dkl12 ? l10n.tillOfflineClosedSession : tillProblemText(l10n, failure),
            key: const ValueKey('till-offline-failure'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        if (session.kept > 0) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.tillOfflineKept(session.kept), key: const ValueKey('till-offline-kept')),
        ],
      ],
    );
  }
}
