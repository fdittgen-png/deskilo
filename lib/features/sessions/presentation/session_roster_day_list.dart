// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sessions of one day on the roster, each with who leads it and how many came and are booked. A tap opens the
// session's people; on a session of one's own still to come, whoever leads it asks for a substitute.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/lexicon.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/providers/activity_words_provider.dart';
import '../domain/session_roster.dart';
import '../providers/session_roster_providers.dart';
import 'session_leader_words.dart';
import 'session_roster_words.dart' show rosterStateWords;
import 'session_substitute_sheet.dart';

/// The sessions of one [day], [mine] only those the reader leads, each opening its people.
class RosterDayList extends ConsumerWidget {
  const RosterDayList({
    super.key,
    required this.workspaceId,
    required this.day,
    required this.mine,
    this.selected,
    this.onOpen,
    required this.onShowAll,
  });

  final String workspaceId;
  final DateTime day;

  /// Only the sessions the reader leads: teachers and organisers alike.
  final bool mine;

  /// At the desk: the session shown beside the list, and how a tap chooses one (else a tap opens its page).
  final String? selected;
  final ValueChanged<String>? onOpen;

  /// Shows everybody's classes of the day, from a day on which the reader gives none.
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (workspaceId: workspaceId, day: day, mine: mine);
    final words = ref.watch(serviceActivityWordsProvider(workspaceId));
    final now = ref.watch(clockProvider).now();
    // beside the day, never before it: while the names are read, and where they could not be, the day is there without them
    final clients = ref.watch(rosterDayClientsProvider(key)).settled ?? const <String, String>{}; // empty-ok: as said above
    return AsyncReadBody<List<RosterDaySession>>.part(
      value: ref.watch(rosterDayProvider(key)).shownRead(keep: ref.watch(keepsShownPeopleProvider)),
      onRetry: () => ref.invalidate(rosterDayProvider(key)),
      data: (sessions) => sessions.isEmpty
          ? _NoneThatDay(workspaceId: workspaceId, day: day, mine: mine, onShowAll: onShowAll)
          : Column(
              children: [
                for (final s in sessions)
                  _SessionTile(
                    session: s,
                    client: clients[s.id],
                    selected: s.id == selected,
                    onOpen: onOpen,
                    activity: words.named(s.service),
                    // #5255 -- a session the reader leads, still planned and not yet started
                    onSubstitute: mine && s.state == RosterSessionState.scheduled && s.startsAt.isAfter(now)
                        ? () => showSubstituteSheet(context, workspaceId: workspaceId, session: s)
                        : null,
                  ),
              ],
            ),
    );
  }
}

/// A day without a session in the list: nobody gives a class, or only the reader gives none, and then how many others
/// there are, with the way to them. While the others are not known the sentence says no more than what is, and a read of
/// them that failed is said, with "Try again".
class _NoneThatDay extends ConsumerWidget {
  const _NoneThatDay({required this.workspaceId, required this.day, required this.mine, required this.onShowAll});

  final String workspaceId;
  final DateTime day;
  final bool mine;
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final all = rosterDayProvider((workspaceId: workspaceId, day: day, mine: false));
    final read = mine ? ref.watch(all) : null;
    final others = mine ? read?.value?.length : 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(others == 0 ? l10n.sessionRosterNone : l10n.sessionRosterNoneMine, key: const ValueKey('roster-none')),
        if (others != null && others > 0)
          TextButton(
            key: const ValueKey('roster-show-others'),
            onPressed: onShowAll,
            child: Text(l10n.sessionRosterShowOthers(others)),
          ),
        if (read case AsyncValue(hasError: true, isLoading: false, :final error?))
          ReadFailureBanner(error: error, onRetry: () => ref.invalidate(all)),
      ],
    );
  }
}

/// One session of the day: its time and service, where it is and who leads it, how many came and are booked; for an
/// appointment who comes, as far as the reader is told, and where it stands.
class _SessionTile extends StatelessWidget {
  const _SessionTile({
    required this.session,
    required this.selected,
    required this.onOpen,
    this.client,
    this.activity,
    this.onSubstitute,
  });

  final RosterDaySession session;
  final bool selected;
  final ValueChanged<String>? onOpen;

  /// Who comes to an appointment; null for a class, and where the reader is not told.
  final String? client;

  /// The activity its service belongs to, for the words; null for none.
  final ActivityWords? activity;

  /// Asks for a substitute; null when the session is not one the reader leads, still to come.
  final VoidCallback? onSubstitute;

  /// An appointment in words: who comes and where it stands, or that nobody has booked it.
  String _appointment(AppLocalizations l10n) => [
    ?client,
    if (session.booked == 0)
      l10n.appointmentNobodyBooked
    else
      rosterStateWords(l10n, session.attended > 0 ? RosterPlaceState.attended : RosterPlaceState.booked),
  ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final one = session.isAppointment;
    final where = sessionWhereAndWho(
      l10n,
      room: session.room,
      leaders: session.leaders,
      practitioner: session.practitioner,
      activity: activity,
    );
    void open() => switch (onOpen) {
      final open? => open(session.id),
      null => context.push(Routes.sessionRosterOf(session.id)),
    };
    final time = format.time(session.startsAt);
    final tile = ListTile(
      key: ValueKey('roster-session-${session.id}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      selectedTileColor: Theme.of(context).colorScheme.primaryContainer,
      selectedColor: Theme.of(context).colorScheme.onPrimaryContainer,
      leading: Icon(selected ? Icons.check_circle : (one ? Icons.person_outline : Icons.groups_outlined)),
      title: Text('${format.time(session.startsAt)} · ${session.service}'),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$where\n'
            '${one ? _appointment(l10n) : l10n.sessionRosterCounts(session.attended, session.booked, session.capacity)}',
          ),
          if (session.capacity > 1)
            LinearProgressIndicator(value: (session.booked / session.capacity).clamp(0.0, 1.0).toDouble()),
        ],
      ),
      isThreeLine: true,
      selected: selected,
      trailing: onOpen == null ? const Icon(Icons.chevron_right) : null,
      onTap: open,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // one button with one name: the words and the bar inside it are drawn, never announced one by one
        Semantics(
          container: true,
          button: true,
          selected: selected,
          label: one
              ? '${session.service}, $time, ${_appointment(l10n)}'
              : session.capacity > 0
              ? l10n.sessionRosterSpoken(session.service, time, session.booked, session.capacity)
              : '${session.service}, $time',
          // recorder-key-exempt: the tile inside it is the control and carries the key
          onTap: open,
          excludeSemantics: true,
          child: tile,
        ),
        if (onSubstitute case final ask?)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: ValueKey('roster-substitute-${session.id}'),
              icon: const Icon(Icons.person_search_outlined),
              onPressed: ask,
              label: Text(l10n.sessionSubstituteAsk),
            ),
          ),
      ],
    );
  }
}
