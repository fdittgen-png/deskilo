// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sessions still to come that wait for their engagement, under the practitioners: those two or more engagements could
// be given under, those whose engagement has ended by their day, and those no engagement covers. Where there is a choice,
// the person picks one and it is saved over the revision the session was read at; where there is none, the line says to
// change the practitioner's engagements. The list names each engagement by its word only.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/session_engagement_choice.dart';
import '../providers/session_providers.dart';
import 'practitioner_engagement_words.dart';
import 'session_refused_text.dart';

class SessionEngagementsWaiting extends ConsumerWidget {
  const SessionEngagementsWaiting({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Column(
      key: const ValueKey('session-engagements-waiting'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.sessionEngagementWaitingTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            HelpDot(
              l10n.sessionEngagementWaitingTitle,
              anchor: HelpAnchor.sessionEngagementsWaiting,
            ),
          ],
        ),
        Text(
          l10n.sessionEngagementWaitingHint,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const FormGap.small(),
        AsyncReadBody<List<SessionEngagementWaiting>>.part(
          value: ref.watch(sessionEngagementsWaitingProvider(workspaceId)).shownRead(filming: ref.watch(recordingPrivacyProvider)),
          onRetry: () =>
              ref.invalidate(sessionEngagementsWaitingProvider(workspaceId)),
          data: (waiting) => waiting.isEmpty
              ? Text(
                  l10n.sessionEngagementWaitingNone,
                  key: const ValueKey('session-engagements-waiting-none'),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final w in waiting)
                      _WaitingSession(workspaceId: workspaceId, session: w),
                  ],
                ),
        ),
      ],
    );
  }
}

/// One waiting session: what and who, when, why it waits, and the engagements it may take.
class _WaitingSession extends ConsumerWidget {
  _WaitingSession({required this.workspaceId, required this.session})
    : super(key: ValueKey('session-engagement-waiting-${session.sessionId}'));

  final String workspaceId;
  final SessionEngagementWaiting session;

  Future<void> _choose(
    BuildContext context,
    WidgetRef ref,
    String engagementId,
  ) async {
    final l10n = context.l10n;
    final refused = await ref
        .read(sessionEngagementCommandsProvider)
        .choose(workspaceId, session, engagementId);
    // read again either way: a choice made from an older read shows the session as it is now
    ref.invalidate(sessionEngagementsWaitingProvider(workspaceId));
    if (!context.mounted) return;
    if (refused == null) {
      AppSnack.success(context, l10n.sessionEngagementChosen);
    } else {
      AppSnack.error(
        context,
        sessionResourceRefusalText(l10n, refused, nameTaken: ''),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final why = switch (session.why) {
      SessionEngagementWait.ended => l10n.sessionEngagementWaitingEnded(
        engagementKindWord(l10n, session.engagementKind!),
      ),
      SessionEngagementWait.choose => l10n.sessionEngagementWaitingChoose,
      SessionEngagementWait.noneCovers =>
        l10n.sessionEngagementWaitingNoneCovers,
    };
    return Card(
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${session.serviceName} · ${session.practitionerName}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Text(format.dateTime(session.startsAt)),
            Text(why, style: Theme.of(context).textTheme.bodySmall),
            if (session.choices.isNotEmpty) ...[
              const FormGap.small(),
              AppDropdownField<String>(
                key: ValueKey('session-engagement-choice-${session.sessionId}'),
                label: l10n.sessionEngagementChoice,
                items: [
                  for (final c in session.choices)
                    (c.id, engagementKindWord(l10n, c.kind)),
                ],
                itemKey: (id) => ValueKey('session-engagement-choice-$id'),
                onChanged: (id) async {
                  if (id != null) await _choose(context, ref, id);
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
