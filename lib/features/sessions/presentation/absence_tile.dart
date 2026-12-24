// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../workspace/providers/business_date_provider.dart';
import '../domain/member_absences.dart';
import 'absence_sheets.dart';
import 'absence_words.dart';

/// One absence: its time, where it stands, the further days asked for beside its end, and what may still be done.
class AbsenceTile extends ConsumerWidget {
  const AbsenceTile({super.key, required this.workspaceId, required this.absence, required this.acts, this.onOpen, this.person});

  final String workspaceId;
  final MemberAbsence absence;

  /// Whether the reader may change it: the person themselves, or whoever manages the members.
  final bool acts;

  /// Whose absence it is, when somebody who manages the members acts for them; null for one's own.
  final AbsentPerson? person;

  /// Opens the page of the absence; null on that page itself.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final days = format.dates(DateShape.weekdayDate);
    final now = ref.watch(clockProvider).now();
    final a = absence;
    final when = absenceWhen(l10n, format, a);
    final backWords = person == null ? l10n.absenceBack : l10n.employmentAbsenceBackFor(person!.name);
    return Column(
      key: ValueKey('absence-${a.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          key: ValueKey('absence-open-${a.id}'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_busy_outlined),
          title: Text(when),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(absenceStateWords(l10n, a), key: ValueKey('absence-state-${a.id}')),
              if (a.reviewOn case final day?) Text(l10n.absenceReviewOn(days.format(day))),
              if (a.askedUntil case final day?)
                Text(l10n.absenceAlsoAsked(days.format(day)), key: ValueKey('absence-asked-${a.id}')),
            ],
          ),
          trailing: onOpen == null ? null : const Icon(Icons.chevron_right),
          onTap: onOpen,
        ),
        if (acts)
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              if (a.returnableAt(now))
                TextButton(
                  key: ValueKey('absence-back-${a.id}'),
                  onPressed: () => unawaited(showAbsenceBackSheet(context, workspaceId: workspaceId, absence: a, person: person)),
                  child: Text(backWords, semanticsLabel: l10n.sessionActOn(backWords, when)),
                ),
              if (a.extendableAt(now))
                TextButton(
                  key: ValueKey('absence-extend-${a.id}'),
                  onPressed: () => unawaited(
                    showAbsenceExtendSheet(
                      context,
                      workspaceId: workspaceId,
                      absence: a,
                      today: ref.read(businessDateOfProvider)(now),
                      person: person,
                    ),
                  ),
                  child: Text(l10n.absenceExtend, semanticsLabel: l10n.sessionActOn(l10n.absenceExtend, when)),
                ),
              if (a.withdrawableAt(now))
                TextButton(
                  key: ValueKey('absence-withdraw-${a.id}'),
                  onPressed: () => unawaited(showAbsenceWithdrawSheet(context, workspaceId: workspaceId, absence: a, person: person)),
                  child: Text(l10n.absenceWithdraw, semanticsLabel: l10n.sessionActOn(l10n.absenceWithdraw, when)),
                ),
            ],
          ),
      ],
    );
  }
}
