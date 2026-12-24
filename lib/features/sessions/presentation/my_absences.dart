// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A person's own time away in one business: every request with where it stands, and the two ways to be away.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../workspace/providers/business_date_provider.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider;
import '../domain/member_absences.dart';
import '../providers/member_absence_providers.dart';
import 'absence_sheets.dart';
import 'absence_tile.dart';

/// The reader's own absences on [days] with what they may do, under the name of [business]. It takes no room while the
/// business keeps no absences.
class MyAbsences extends ConsumerWidget {
  const MyAbsences({super.key, required this.days, required this.business, this.openOnly = false});

  final AbsenceDays days;
  final String business;

  /// Shows only what still stands or waits, for a page that is about something else.
  final bool openOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(absencesOnProvider)) return const SizedBox.shrink();
    final l10n = context.l10n;
    final now = ref.watch(clockProvider).now();
    final workspaceId = days.workspaceId;
    return Column(
      key: const ValueKey('my-absences'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const FormGap(),
        Text(l10n.absenceAt(business), style: Theme.of(context).textTheme.titleSmall),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            TextButton.icon(
              key: const ValueKey('absence-ask'),
              icon: const Icon(Icons.event_busy_outlined),
              label: Text(l10n.absenceAsk),
              onPressed: () => unawaited(
                showAbsenceAskSheet(
                  context,
                  workspaceId: workspaceId,
                  business: business,
                  today: ref.read(businessDateOfProvider)(now),
                ),
              ),
            ),
            TextButton.icon(
              key: const ValueKey('absence-report'),
              icon: const Icon(Icons.report_outlined),
              label: Text(l10n.absenceReport),
              onPressed: () => unawaited(showAbsenceReportSheet(context, workspaceId: workspaceId, business: business)),
            ),
          ],
        ),
        AsyncReadBody<List<MemberAbsence>>.part(
          value: ref.watch(absencesProvider(days)).shownRead(keep: ref.watch(keepsShownPeopleProvider)),
          onRetry: () => ref.invalidate(absencesProvider(days)),
          retryKey: const ValueKey('my-absences-retry'),
          data: (absences) {
            final mine = [
              for (final a in absences)
                if (a.mine && (!openOnly || a.openAt(now))) a,
            ];
            if (mine.isEmpty) {
              return openOnly
                  ? const SizedBox.shrink()
                  : Text(l10n.absenceNone, key: const ValueKey('my-absences-none'));
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final a in mine)
                  AbsenceTile(
                    workspaceId: workspaceId,
                    absence: a,
                    acts: true,
                    onOpen: () => unawaited(context.push(Routes.absenceOf(a.id))),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// The page of a person's own absences, opened from Me; it needs no classes.
class MyAbsencesScreen extends ConsumerWidget {
  const MyAbsencesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).settled;
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.absenceMine,
        actions: [HelpDot(l10n.absenceMine, anchor: HelpAnchor.absences)],
      ),
      body: workspace == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: AppSpacing.gutterAll,
              child: MyAbsences(days: ref.watch(absenceDaysAroundProvider(workspace.id)), business: workspace.name),
            ),
    );
  }
}
