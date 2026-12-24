// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One absence, and the list of every session left without a teacher.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart'
    show currentWorkspaceProvider, enabledFeaturesSyncProvider, myPermissionsProvider;
import '../domain/member_absences.dart';
import '../providers/member_absence_providers.dart';
import 'absence_tile.dart';
import 'absence_words.dart';
import 'touched_session_tile.dart';

/// A page of one column under a title, with the help of the absences.
class _AbsencePage extends StatelessWidget {
  const _AbsencePage({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: pageBar(context, title: title, actions: [HelpDot(title, anchor: HelpAnchor.absences)]),
    body: SingleChildScrollView(
      padding: AppSpacing.gutterAll,
      child: child,
    ),
  );
}

/// One absence as its reader may know it: the person themselves, whoever decides before they answer, and whoever plans.
class AbsenceScreen extends ConsumerWidget {
  const AbsenceScreen({super.key, required this.absenceId});

  final String absenceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).settled?.id;
    if (workspaceId == null) return _AbsencePage(title: l10n.absenceMine, child: const SizedBox.shrink());
    final days = ref.watch(absenceDaysAroundProvider(workspaceId));
    return _AbsencePage(
      title: l10n.absenceMine,
      child: AsyncReadBody<List<MemberAbsence>>.part(
        value: ref.watch(absencesProvider(days)).shownRead(keep: ref.watch(keepsShownPeopleProvider)),
        onRetry: () => ref.invalidate(absencesProvider(days)),
        retryKey: const ValueKey('absence-retry'),
        data: (absences) => switch (absences.where((a) => a.id == absenceId).firstOrNull) {
          final absence? => _AbsenceBody(workspaceId: workspaceId, absence: absence),
          null => Text(l10n.refusalAbsenceUnknown, key: const ValueKey('absence-unknown')),
        },
      ),
    );
  }
}

/// The absence found: who, when, the reason where the reader may know it, the acts, and the sessions concerned.
class _AbsenceBody extends ConsumerWidget {
  const _AbsenceBody({required this.workspaceId, required this.absence});

  final String workspaceId;
  final MemberAbsence absence;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = absence;
    final manages = ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageMembers);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (a.person.isNotEmpty) Text(a.person, style: Theme.of(context).textTheme.titleMedium),
        // a reader who learns the interval alone never asks for the reason
        if (a.state != AbsenceState.away) _Reason(workspaceId: workspaceId, absenceId: a.id),
        AbsenceTile(workspaceId: workspaceId, absence: a, acts: a.mine || manages),
        if (ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessions))
          _Touched(workspaceId: workspaceId, absence: a),
      ],
    );
  }
}

/// The reason of the absence for the person and for whoever decides; nothing for anybody the server refuses it to.
class _Reason extends ConsumerWidget {
  const _Reason({required this.workspaceId, required this.absenceId});

  final String workspaceId;
  final String absenceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      switch (ref.watch(absenceKindProvider((workspaceId: workspaceId, absenceId: absenceId)))) {
        AsyncData(:final value?) => Text(
          context.l10n.absenceReason(absenceKindWords(context.l10n, value)),
          key: const ValueKey('absence-kind'),
        ),
        _ => const SizedBox.shrink(),
      };
}

/// The sessions one absence touches, each with its acts.
class _Touched extends ConsumerWidget {
  const _Touched({required this.workspaceId, required this.absence});

  final String workspaceId;
  final MemberAbsence absence;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final key = (workspaceId: workspaceId, absenceId: absence.id);
    return Column(
      key: const ValueKey('absence-sessions'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        Text(l10n.absenceSessions, style: Theme.of(context).textTheme.titleSmall),
        AsyncReadBody<List<TouchedSession>>.part(
          value: ref.watch(absenceSessionsProvider(key)).shownRead(keep: ref.watch(keepsShownPeopleProvider)),
          onRetry: () => ref.invalidate(absenceSessionsProvider(key)),
          retryKey: const ValueKey('absence-sessions-retry'),
          data: (sessions) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(sessions.isEmpty ? l10n.absenceSessionsNone : l10n.absenceSessionsLead),
              for (final s in sessions) TouchedSessionTile(workspaceId: workspaceId, session: s, own: absence.mine),
            ],
          ),
        ),
      ],
    );
  }
}

/// Every session to come that an absence left without a teacher; a session leaves the list once somebody teaches it, it
/// is moved out of the absence or it is called off.
class OpenSessionsScreen extends ConsumerWidget {
  const OpenSessionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).settled?.id;
    if (workspaceId == null) return _AbsencePage(title: l10n.absenceOpenTitle, child: const SizedBox.shrink());
    return _AbsencePage(
      title: l10n.absenceOpenTitle,
      child: AsyncReadBody<List<OpenSession>>.part(
        value: ref
            .watch(sessionsWithoutTeacherProvider(workspaceId))
            .shownRead(keep: ref.watch(keepsShownPeopleProvider)),
        onRetry: () => readAbsencesAgain(ref),
        retryKey: const ValueKey('absence-open-retry'),
        data: (open) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (open.isEmpty) Text(l10n.absenceOpenNone, key: const ValueKey('absence-open-none')),
            for (final o in open)
              TouchedSessionTile(
                workspaceId: workspaceId,
                session: o.session,
                own: o.absence.mine,
                away: o.absence.person,
              ),
          ],
        ),
      ),
    );
  }
}
