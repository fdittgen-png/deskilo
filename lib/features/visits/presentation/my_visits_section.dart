// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1835 — My visits: the account's guest visits, every business, newest first, under a heading that says in one line that a
// visit is not a membership. Each is drawn as every date of the person's; a tap opens it, and there it is called off while
// it lies ahead. The server answers, and the list re-reads what it holds.
//
// My places and My reservations show the same heading and the same entries.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/me_kit/me_columns.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../domain/guest_participation.dart';
import '../providers/visits_providers.dart';
import 'my_visit_sheet.dart';

class MyVisitsSection extends ConsumerWidget {
  const MyVisitsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visits =
        ref.watch(myGuestVisitsProvider).value ?? const <GuestParticipation>[];
    if (visits.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('me-visits'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const MyVisitsHeading(),
        MeColumns(least: MeColumns.wide, children: [for (final visit in visits) GuestVisitEntry(visit: visit)]),
      ],
    );
  }
}

/// What stands over the person's visits: their name, and that a visit is not a membership.
class MyVisitsHeading extends StatelessWidget {
  const MyVisitsHeading({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      MeHeading(context.l10n.myVisitsTitle),
      Padding(
        padding: const EdgeInsets.only(left: MeSpace.s4, right: MeSpace.s4, bottom: MeSpace.s1),
        child: Text(
          context.l10n.myVisitsHelp,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: MeTokens.of(context).secondaryText),
        ),
      ),
    ],
  );
}

/// One guest visit: its day and hours, where it goes to and where it stands.
class GuestVisitEntry extends ConsumerWidget {
  const GuestVisitEntry({super.key, required this.visit});

  final GuestParticipation visit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final format = ref.watch(appFormatProvider), standing = visitStanding(visit.status);
    final starts = format.wall(visit.startsAt), site = visit.siteName ?? '';
    final (:from, :to) = meDayColumn(format, starts);
    return MeEntry(
      key: ValueKey('me-visit-${visit.id}'),
      title: [visit.workspaceName, if (site.isNotEmpty) site].join(' · '),
      hue: MeTokens.of(context).sourceHueOf(visit.workspaceId),
      standing: standing,
      from: from,
      to: to,
      lines: [
        Text(visitWhen(format, visit, now: ref.watch(clockOfProvider(visit.workspaceId)).now())),
        MeStandingWords(
          visitStatusWords(context.l10n, visit.status),
          key: ValueKey('me-visit-status-${visit.status.name}'),
          standing: standing,
        ),
      ],
      onTap: () => showAppSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => MyVisitSheet(visit: visit),
      ),
    );
  }
}
