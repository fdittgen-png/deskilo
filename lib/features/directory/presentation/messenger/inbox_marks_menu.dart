// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3611 -- what a person marks a conversation with, once for every way of asking: pin and archive always, kept on this
// device where the server has no place for them; mute and mark unread where the server keeps the conversation's flags.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/kit/row_menu.dart';
import '../../domain/inbox_order.dart';
import '../../domain/messenger.dart';
import '../../providers/inbox_marks.dart';
import '../../providers/messenger_providers.dart';

/// A mark chosen from a conversation's menu; its name is the row action's id.
enum _Mark { pin, mute, unread, archive }

/// The marks as they are now: a business conversation's are the server's, every other kind keeps this device's.
InboxMarked inboxMarksOf(WidgetRef ref) {
  final marks = ref.watch(inboxMarksProvider);
  return (
    pinned: (entry) => entry.flags?.pinned ?? marks.pinned.contains(entry.key),
    archived: (entry) => entry.flags?.archived ?? marks.archived.contains(entry.key),
  );
}

/// The menu of [entry], whose [marks] are as they are now.
List<RowAction> inboxMarkActions(BuildContext context, WidgetRef ref, InboxEntry entry, InboxMarked marks) {
  final l10n = context.l10n, flags = entry.flags;
  final pinned = marks.pinned(entry), archived = marks.archived(entry);
  RowAction action(_Mark mark, String label, IconData icon) => RowAction(
    id: mark.name,
    label: label,
    icon: icon,
    // recorder-key-exempt: the RowMenu keys this entry <keyPrefix>-<id>
    onSelected: () => _apply(context, ref, entry, mark, pinned: pinned, archived: archived),
  );
  return [
    action(_Mark.pin, pinned ? l10n.conversationUnpin : l10n.conversationPin, Icons.push_pin_outlined),
    if (flags != null) ...[
      if (flags.muted)
        action(_Mark.mute, l10n.conversationUnmute, Icons.notifications_active_outlined)
      else
        action(_Mark.mute, l10n.conversationMute, Icons.notifications_off_outlined),
      if (entry.unread == 0) action(_Mark.unread, l10n.conversationMarkUnread, Icons.mark_chat_unread_outlined),
    ],
    action(_Mark.archive, archived ? l10n.conversationUnarchive : l10n.conversationArchive, Icons.archive_outlined),
  ];
}

Future<void> _apply(
  BuildContext context,
  WidgetRef ref,
  InboxEntry entry,
  _Mark mark, {
  required bool pinned,
  required bool archived,
}) async {
  final flags = entry.flags;
  if (flags == null) {
    final kept = ref.read(inboxMarksProvider.notifier);
    if (mark == _Mark.pin) kept.togglePin(entry.key);
    if (mark == _Mark.archive) kept.toggleArchive(entry.key);
    return;
  }
  // the server's own: set there, then read again
  final actions = ref.read(messengerActionsProvider(source: entry.source)), id = entry.contextId;
  if (!context.mounted) return;
  await runGuarded(
    context,
    domain: 'messages',
    message: 'conversation flags failed',
    action: () => switch (mark) {
      _Mark.pin => actions.setConversationFlags(id, pinned: !pinned),
      _Mark.mute => actions.setConversationFlags(id, muted: !flags.muted),
      _Mark.archive => actions.setConversationFlags(id, archived: !archived),
      _Mark.unread => actions.markConversationUnread(id),
    },
  );
  ref.invalidate(messengerInboxProvider);
}
