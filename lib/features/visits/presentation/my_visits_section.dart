// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1835 — Me › Home › My visits: the account's guest visits, every space,
// newest first, each saying in one line that it is a visit and not a
// membership. The guest's one action is to cancel what still lies ahead;
// the server answers, and the list re-reads what it holds.
//
// #2553 C4 -- My reservations shows the same card, in its own kind, with
// the shape and padding of its own cards.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/me_kit/me_columns.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/guest_participation.dart';
import '../providers/visits_providers.dart';

class MyVisitsSection extends ConsumerWidget {
  const MyVisitsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final visits =
        ref.watch(myGuestVisitsProvider).value ?? const <GuestParticipation>[];
    if (visits.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('me-visits'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeHeading(l10n.myVisitsTitle),
        Padding(
          padding: const EdgeInsets.fromLTRB(MeSpace.s4, 0, MeSpace.s4, MeSpace.s1),
          child: Text(
            l10n.myVisitsHelp,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: MeTokens.of(context).secondaryText),
          ),
        ),
        MeColumns(least: _columnWidth, children: [for (final visit in visits) GuestVisitEntry(visit: visit)]),
      ],
    );
  }
}

/// What the words of a visit and its button need beside each other.
const double _columnWidth = 400;

/// One guest visit, drawn as every date of the person's: where, when, that it is a visit and not a membership, and Cancel
/// while it lies ahead.
class GuestVisitEntry extends ConsumerStatefulWidget {
  const GuestVisitEntry({super.key, required this.visit});

  final GuestParticipation visit;

  @override
  ConsumerState<GuestVisitEntry> createState() => _GuestVisitState();
}

class _GuestVisitState extends ConsumerState<GuestVisitEntry> {
  bool _busy = false;

  Future<void> _cancel() async {
    if (_busy) return;
    setState(() => _busy = true);
    final l10n = context.l10n;
    GuestVisitCancelOutcome? outcome;
    await runGuarded(
      context,
      domain: 'visits',
      message: 'visit cancel failed',
      action: () async => outcome = await ref
          .read(guestVisitActionsProvider)
          .cancel(widget.visit.id),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (outcome == GuestVisitCancelOutcome.refused) {
      AppSnack.error(
        context,
        l10n.visitCancelFailed,
      );
    }
    // Whatever the server answered, the list shows what it holds now.
    ref.invalidate(myGuestVisitsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final visit = widget.visit;
    final format = ref.watch(appFormatProvider), year = ref.watch(clockProvider).now().year;
    final starts = format.wall(visit.startsAt), ends = format.wall(visit.endsAt);
    // the year is said where it is not this one
    final day = format.dates(starts.year == year ? DateShape.weekday : DateShape.weekdayDate).format(starts);
    final (:from, :to) = meDayColumn(format, starts);
    final until = DateUtils.isSameDay(starts, ends)
        ? format.wallTime(ends)
        : '${format.dates(DateShape.weekdayMonthDay).format(ends)}, ${format.wallTime(ends)}';
    final where = visit.siteName == null || visit.siteName!.isEmpty
        ? visit.workspaceName
        : '${visit.workspaceName} · ${visit.siteName}';
    final standing = switch (visit.status) {
      GuestVisitStatus.requested => MeStanding.waiting,
      GuestVisitStatus.confirmed || GuestVisitStatus.unknown => MeStanding.settled,
      GuestVisitStatus.declined || GuestVisitStatus.cancelled || GuestVisitStatus.expired => MeStanding.over,
    };
    final hue = MeTokens.of(context).sourceHueOf(visit.workspaceId);
    return MeEntry(
      key: ValueKey('me-visit-${visit.id}'),
      title: where,
      hue: hue,
      standing: standing,
      from: from,
      to: to,
      lines: [
        Text('$day, ${format.wallTime(starts)} – $until'),
        MeStandingWords(
          _guestVisitStatusLabel(l10n, visit.status),
          key: ValueKey('me-visit-status-${visit.status.name}'),
          standing: standing,
        ),
        Text(l10n.visitGuestNote),
      ],
      button: visit.status.cancellable
          ? TextButton(
              key: ValueKey('me-visit-cancel-${visit.id}'),
              onPressed: _busy ? null : _cancel,
              child: Text(l10n.visitCancel),
            )
          : null,
    );
  }
}

/// One word per status, in the reader's language; an unknown status is
/// shown as the server sent it, never as something it is not.
String _guestVisitStatusLabel(AppLocalizations l10n, GuestVisitStatus status) =>
    switch (status) {
      GuestVisitStatus.requested => l10n.visitStatusRequested,
      GuestVisitStatus.confirmed => l10n.visitStatusConfirmed,
      GuestVisitStatus.declined => l10n.visitStatusDeclined,
      GuestVisitStatus.cancelled => l10n.visitStatusCancelled,
      GuestVisitStatus.expired => l10n.visitStatusExpired,
      GuestVisitStatus.unknown => '?',
    };
