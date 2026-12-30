// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One conversation of the inbox, as the calendar shows a date: the bar in the colour of its business, a face for whom it is
// with, the latest words, when, and how many of them are new.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/calendar_days.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/kit/row_menu.dart';
import '../../../../core/ui/me_kit/me_entry.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../../core/ui/private_value.dart';
import '../../../workspace/domain/member_note_refs.dart';
import '../../../workspace/providers/recorded_note_words.dart';
import '../../domain/messenger.dart';
import 'context_labels.dart';
import 'conversation_face.dart';
import 'environment_pill.dart';

/// A tap opens the conversation. Its marks (pin, mute, mark unread, archive) open from the ⋯ that comes under a mouse or
/// with the keyboard, a right click, a long press or the context-menu key.
class InboxListRow extends ConsumerWidget {
  const InboxListRow({
    super.key,
    required this.entry,
    required this.servers,
    required this.pinned,
    required this.selected,
    required this.onOpen,
    required this.marks,
  });

  final InboxEntry entry;
  final Map<String, String> servers;
  final bool pinned, selected;
  final VoidCallback onOpen;
  final List<RowAction> marks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, t = MeTokens.of(context), business = entry.workspaceId;
    return RowMenu(
      actions: marks,
      keyPrefix: 'inbox-menu',
      buttonKey: ValueKey('inbox-marks-${entry.contextId}'),
      button: RowMenuButton.over,
      child: MeEntry(
        key: ValueKey('inbox-entry-${entry.contextId}'),
        hue: business == null ? null : t.sourceHueOf(business),
        open: selected,
        strong: entry.unread > 0,
        face: ConversationFace(kind: entry.kind, title: entry.title, business: entry.workspaceId, here: entry.source.isEmpty),
        title: entry.title,
        corner: _Corner(entry: entry, pinned: pinned),
        lines: [
          _LastWords(entry),
          Row(
            spacing: MeSpace.s2,
            children: [
              Expanded(
                child: ConversationPlace(
                  contextSubtitle(l10n, entry, servers),
                  workspaceId: entry.isRemote ? null : entry.workspaceId,
                ),
              ),
              if (entry.unread > 0)
                Badge.count(key: ValueKey('inbox-unread-${entry.contextId}'), count: entry.unread),
            ],
          ),
        ],
        onTap: onOpen,
      ),
    );
  }
}

/// The latest words. They are private: where the mask is offered they stay hidden until they are asked for; where the
/// conversation takes place does not.
class _LastWords extends ConsumerWidget {
  const _LastWords(this.entry);

  final InboxEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = MeTokens.of(context), text = Theme.of(context).textTheme, unread = entry.unread > 0;
    return PrivateValue(
      onlyWhereOffered: true,
      inLine: true,
      revealKey: ValueKey('inbox-preview-reveal-${entry.contextId}'),
      child: Text(
        notePreview(
          entry.lastBody,
          words: ref.watch(noteWordsShownProvider),
          max: 120,
          referenceFallback: context.l10n.uxLinkedReference,
        ),
        key: ValueKey('inbox-preview-${entry.contextId}'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: text.bodyMedium?.copyWith(color: unread ? t.text : t.secondaryText),
      ),
    );
  }
}

/// When the latest words were said, with the marks the person set.
class _Corner extends ConsumerWidget {
  const _Corner({required this.entry, required this.pinned});

  final InboxEntry entry;
  final bool pinned;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = MeTokens.of(context), format = ref.watch(appFormatProvider);
    final now = format.wall(ref.watch(realClockProvider).now()), at = format.wall(entry.lastAt);
    Widget mark(String key, IconData icon) =>
        Icon(icon, key: ValueKey('$key-${entry.contextId}'), size: MeSpace.s4, color: t.secondaryText);
    return Visibility(
      // its room stays: the ⋯ takes the place of the words, and nothing moves
      visible: !RowMenuShown.of(context),
      maintainSize: true,
      maintainAnimation: true,
      maintainState: true,
      child: Row(
        spacing: MeSpace.s1,
        children: [
          if (entry.flags?.muted ?? false) mark('inbox-muted', Icons.notifications_off_outlined),
          if (pinned) mark('inbox-pinned', Icons.push_pin_outlined),
          Text(
            // today and yesterday stand in the heading, an older day does not
            calendarDaysBetween(at, now) < 2
                ? format.time(entry.lastAt)
                : format.dates(at.year == now.year ? DateShape.monthDay : DateShape.date).format(at),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: entry.unread > 0 ? t.accent : t.secondaryText),
          ),
        ],
      ),
    );
  }
}
