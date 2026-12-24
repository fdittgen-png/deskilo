// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The time away of one member on their record, for whoever manages the members: what stands or waits, a way to ask for
// time away, a way to report the person away, and the end of it when they are back. The reason is shown nowhere here.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/async_read_body.dart';
import '../../workspace/providers/business_date_provider.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider;
import '../providers/member_absence_providers.dart';
import 'absence_sheets.dart';
import 'absence_tile.dart';

/// The open absences of [person] in [workspaceId] with the acts of whoever manages the members.
class PersonAbsences extends ConsumerWidget {
  const PersonAbsences({super.key, required this.workspaceId, required this.person});

  final String workspaceId;
  final AbsentPerson person;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final now = ref.watch(clockProvider).now();
    final business = ref.watch(currentWorkspaceProvider).value?.name ?? '';
    final days = ref.watch(absenceDaysAroundProvider(workspaceId));
    return Column(
      key: const ValueKey('person-absences'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            TextButton.icon(
              key: const ValueKey('person-absence-ask'),
              icon: const Icon(Icons.event_busy_outlined),
              label: Text(l10n.employmentAbsenceAskFor(person.name)),
              onPressed: () => unawaited(
                showAbsenceAskSheet(
                  context,
                  workspaceId: workspaceId,
                  business: business,
                  today: ref.read(businessDateOfProvider)(now),
                  person: person,
                ),
              ),
            ),
            TextButton.icon(
              key: const ValueKey('person-absence-report'),
              icon: const Icon(Icons.report_outlined),
              label: Text(l10n.employmentAbsenceReportFor(person.name)),
              onPressed: () => unawaited(
                showAbsenceReportSheet(context, workspaceId: workspaceId, business: business, person: person),
              ),
            ),
          ],
        ),
        AsyncReadBody<List<MemberAbsence>>.part(
          value: ref.watch(absencesProvider(days)).shownRead(keep: ref.watch(keepsShownPeopleProvider)),
          onRetry: () => ref.invalidate(absencesProvider(days)),
          retryKey: const ValueKey('person-absences-retry'),
          data: (absences) {
            final open = [
              for (final a in absences)
                if (a.memberId == person.memberId && a.openAt(now)) a,
            ];
            if (open.isEmpty) return Text(l10n.employmentAbsenceNone, key: const ValueKey('person-absences-none'));
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final a in open) AbsenceTile(workspaceId: workspaceId, absence: a, acts: true, person: person),
              ],
            );
          },
        ),
      ],
    );
  }
}
