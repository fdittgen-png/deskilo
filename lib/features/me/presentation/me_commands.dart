// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S8 -- what Me's command bar finds and does. Actions: go to each destination the person shows, a new meeting,
// a new message, find a place, who sees me. Places: the places the person belongs to here, entered as from their tile.
// People: the conversations of the inbox, opened in Messages. A day typed as a date (2026-12-15, or the person's own
// short form, with or without its year): the calendar on that day. Nothing is read for the bar alone: it finds in what
// Me has already read, so it answers as the person types.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/shell/space_entry.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/clock.dart';
import '../../directory/domain/messenger.dart';
import '../../directory/presentation/messenger/open_inbox_entry.dart';
import '../../directory/providers/messenger_providers.dart';
import '../../workspace/domain/workspace.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/me_functions.dart';
import '../providers/me_calendar_providers.dart';
import 'kit/me_command_bar.dart';
import 'me_meeting_form.dart';
import 'me_messages_tab.dart' show meNewMessagePath;
import 'me_shell.dart';

class MeCommands {
  const MeCommands(
    this.context,
    this.ref, {
    required this.tabs,
    required this.open,
  });

  final BuildContext context;
  final WidgetRef ref;

  /// The destinations the person shows: only those are offered.
  final List<MeTab> tabs;

  /// Opens a destination, keeping its stack.
  final void Function(MeTab tab) open;

  /// The most of one group listed: the bar stays a glance.
  static const int perGroup = 6;

  /// Opens the bar.
  Future<void> show() => MeCommandBar.show(
    context,
    find: find,
    hint: context.l10n.meCommandHint,
    none: context.l10n.meCommandNone,
  );

  /// What [query] finds, by group: actions, then places, people and the day.
  List<MeCommand> find(String query) {
    final q = query.toLowerCase();
    bool hit(String text) => q.isEmpty || text.toLowerCase().contains(q);
    return [
      ..._actions().where((c) => hit(c.label)),
      if (q.isNotEmpty) ...[
        ..._places(hit).take(perGroup),
        ..._people(hit).take(perGroup),
        ?_day(query),
      ],
    ];
  }

  List<MeCommand> _actions() {
    final l10n = context.l10n;
    final group = l10n.meCommandActions;
    final meetings =
        tabs.contains(MeTab.calendar) &&
        ref.read(meFunctionShownProvider(MeFunction.meetings));
    return [
      for (final tab in tabs)
        MeCommand(
          id: 'go-${tab.wire}',
          group: group,
          icon: tab.icon,
          label: tab.destinationLabel(l10n),
          run: () => open(tab),
        ),
      if (meetings)
        MeCommand(
          id: 'new-meeting',
          group: group,
          icon: Icons.event_outlined,
          label: l10n.meMeetingNew,
          run: () => unawaited(_newMeeting()),
        ),
      if (tabs.contains(MeTab.messages))
        MeCommand(
          id: 'new-message',
          group: group,
          icon: Icons.edit_outlined,
          label: l10n.meCommandNewMessage,
          run: () => context.go(meNewMessagePath),
        ),
      if (tabs.contains(MeTab.discover))
        MeCommand(
          id: 'find-place',
          group: group,
          icon: Icons.travel_explore_outlined,
          label: l10n.portalDiscover,
          run: () => context.go('${MeTab.discover.path}?focus=search'),
        ),
      MeCommand(
        id: 'who-sees-me',
        group: group,
        icon: Icons.visibility_outlined,
        label: l10n.visibilityTitle,
        run: () => context.go(MeTab.me.path),
      ),
    ];
  }

  Future<void> _newMeeting() async {
    open(MeTab.calendar);
    final set = await showMeMeetingForm(
      context,
      ref.read(meMeetingCommandsProvider),
      now: ref.read(clockProvider).now,
    );
    if (set) ref.invalidate(meCalendarProvider);
  }

  Iterable<MeCommand> _places(bool Function(String) hit) sync* {
    final group = context.l10n.meTabSpacesShort;
    final read = ref.read(myWorkspacesProvider).value;
    final places = read ?? const <Workspace>[]; // empty-ok: unread, unfound
    for (final w in places) {
      if (!hit(w.name)) continue;
      yield MeCommand(
        id: 'place-${w.id}',
        group: group,
        icon: Icons.place_outlined,
        label: w.name,
        run: () => unawaited(enterSpace(context, ref, w)),
      );
    }
  }

  Iterable<MeCommand> _people(bool Function(String) hit) sync* {
    final group = context.l10n.overviewGroupPeople;
    final read = ref.read(messengerInboxProvider).value?.entries;
    final people = read ?? const <InboxEntry>[]; // empty-ok: unread, unfound
    for (final e in people) {
      if (e.title.isEmpty || !hit(e.title)) continue;
      yield MeCommand(
        id: 'person-${e.source}/${e.contextId}',
        group: group,
        icon: Icons.forum_outlined,
        label: e.title,
        detail: e.workspaceName.isEmpty ? null : e.workspaceName,
        run: () {
          open(MeTab.messages);
          unawaited(openInboxEntry(context, ref, e));
        },
      );
    }
  }

  MeCommand? _day(String query) {
    if (!tabs.contains(MeTab.calendar)) return null;
    final day = dayOf(
      query,
      Localizations.localeOf(context).toString(),
      ref.read(clockProvider).now(),
    );
    if (day == null) return null;
    final l10n = context.l10n;
    return MeCommand(
      id: 'day',
      group: l10n.meCommandDays,
      icon: Icons.calendar_today_outlined,
      label: l10n.meCommandOpenDay(personalFormatOf(context).date(day)),
      run: () => context.go(
        '${MeTab.calendar.path}?day=${DateFormat('yyyy-MM-dd').format(day)}',
      ),
    );
  }

  /// The day [text] names: an ISO date, or [locale]'s short date with or without its year (then this year, from [now]).
  static DateTime? dayOf(String text, String locale, DateTime now) {
    final t = text.trim();
    if (t.length < 3 || !t.contains(RegExp('[0-9]'))) return null;
    final iso = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(t)
        ? DateTime.tryParse(t)
        : null;
    if (iso != null) return iso;
    for (final (format, withYear) in [
      (DateFormat.yMd(locale), true),
      (DateFormat.Md(locale), false),
    ]) {
      try {
        final d = format.parseStrict(t);
        return withYear ? d : DateTime(now.year, d.month, d.day);
      } on FormatException {
        continue;
      }
    }
    return null;
  }
}
