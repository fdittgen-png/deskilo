// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands over the inbox, where the calendar has its own: the tools beside the page's name, and the line it is narrowed
// by, the views first and then where the conversations take place.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/ui/board/board_tools.dart';
import '../../../../core/ui/me_kit/me_narrow.dart';
import '../../../../core/ui/me_kit/me_source_chip.dart';
import '../../domain/inbox_order.dart';
import '../directory_pages.dart';

/// A new conversation leads; a new group and the starred messages stand behind the three dots.
List<BoardTool> inboxTools(BuildContext context) => [
  BoardTool.keyed(
    key: const ValueKey('unified-inbox-people'),
    icon: Icons.edit_outlined,
    label: context.l10n.newConversationTitle,
    onPressed: () => context.push(Routes.accountMessages),
    place: BoardToolPlace.primary,
  ),
  BoardTool.keyed(
    key: const ValueKey('unified-inbox-new-group'),
    icon: Icons.group_add_outlined,
    label: context.l10n.meGroupAdd,
    onPressed: () => createGroupPage.open<void>(context, null),
  ),
  BoardTool.keyed(
    key: const ValueKey('unified-inbox-starred'),
    icon: Icons.star_outline,
    label: context.l10n.messengerStarred,
    onPressed: () => starredMessagesPage.open<void>(context, null),
  ),
];

class InboxNarrowingLine extends StatelessWidget {
  const InboxNarrowingLine({
    super.key,
    required this.by,
    required this.unread,
    required this.businesses,
    required this.tests,
    required this.people,
    required this.onView,
    required this.onPlace,
  });

  final InboxNarrowing by;
  final int unread;

  /// The names of the businesses the conversations take place in, by their ids.
  final Map<String, String> businesses;

  /// Which of them hold test data.
  final Set<String> tests;

  /// Whether some take place between people.
  final bool people;
  final ValueChanged<InboxView> onView;
  final ValueChanged<String?> onPlace;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return MeNarrowing(
      choice: MeChoice<InboxView>(
        views: [
          (value: InboxView.all, label: l10n.inboxFilterAll, key: const ValueKey('unified-inbox-all')),
          (
            value: InboxView.unread,
            label: unread > 0 ? '${l10n.inboxFilterUnread} · $unread' : l10n.inboxFilterUnread,
            key: const ValueKey('unified-inbox-unread'),
          ),
          (value: InboxView.archived, label: l10n.inboxFilterArchived, key: const ValueKey('unified-inbox-archived')),
        ],
        chosen: by.view,
        onChosen: onView,
      ),
      // one place has nothing to be narrowed by
      line: businesses.length + (people ? 1 : 0) < 2
          ? null
          : MeBusinessLine(
              keys: 'unified-inbox-place',
              businesses: businesses,
              tests: tests,
              chosen: by.place,
              onChosen: onPlace,
              more: [
                if (people)
                  MeSourceChip(
                    chipKey: const ValueKey('unified-inbox-place-people'),
                    label: l10n.messengerContextAccount,
                    icon: Icons.person_outline,
                    selected: by.place == betweenPeople,
                    onSelected: () => onPlace(by.place == betweenPeople ? null : betweenPeople),
                  ),
              ],
            ),
    );
  }
}
