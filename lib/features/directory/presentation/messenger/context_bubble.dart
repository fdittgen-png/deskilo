// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/kit/row_menu.dart';
import '../../../workspace/presentation/widgets/member_note_body.dart';
import '../../../workspace/presentation/widgets/message_tile.dart';
import '../../../workspace/presentation/widgets/note_check.dart';
import '../../domain/message_marks.dart';
import '../../domain/messenger.dart';
import 'message_marks.dart';
import 'reaction_strip.dart';

/// #1824 — one message of an account conversation, an inquiry or a space conversation opened from the unified inbox: its
/// origin line when it is a forward, its receipt when it is mine, and the way into its actions. A system line renders as
/// [MessageNoticeLine] instead.
class ContextBubble extends ConsumerWidget {
  const ContextBubble({
    super.key,
    required this.message,
    this.onActions,
    this.marks = MessageMarks.none,
    this.onReact,
    this.selfId,
    this.color,
    this.follows = false,
    this.named = true,
  });

  final ContextMessage message;

  /// Opens what can be done with it: the ⋯ that comes with a mouse or the keyboard, a right click, a long press.
  final VoidCallback? onActions;

  /// Reactions, stars and edits of the thread (0382).
  final MessageMarks marks;
  final ValueChanged<String>? onReact;

  /// #2216 — my account, so a mention of me stands out.
  final String? selfId;

  /// The colour of the business the conversation takes place in; none between people.
  final Color? color;

  /// Whether it follows another message of the same person.
  final bool follows;

  /// Whether several people may write here, so that each message says who did.
  final bool named;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = message.id, notice = message.notice;
    if (notice != null) return MessageNoticeLine(key: ValueKey('context-notice-$id'), notice: notice);
    final l10n = context.l10n, mine = message.mine, onActions = this.onActions, origin = message.forwardedFrom;
    final ink = Theme.of(context).colorScheme.onSurface, quiet = MessageTile.quietOf(context);
    final read = message.readAt != null;
    return LayoutBuilder(
      builder: (context, room) => Align(
        alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
        child: RowMenu(
          keyPrefix: 'context-menu-$id',
          buttonKey: ValueKey('context-actions-$id'),
          tooltip: l10n.messengerMessageActions,
          button: onActions == null ? RowMenuButton.none : RowMenuButton.onHover,
          buttonFirst: mine,
          expand: false,
          focusable: onActions != null,
          opens: onActions,
          actions: [
            if (onActions != null)
              // recorder-key-exempt: the RowMenu keys this entry <keyPrefix>-<id>
              RowAction(id: 'open', label: l10n.messengerMessageActions, onSelected: onActions),
          ],
          child: MessageTile(
            key: ValueKey('context-bubble-$id'),
            mine: mine,
            widest: MessageTile.widestIn(room.maxWidth),
            color: color,
            follows: follows,
            author: mine || !named || message.authorName.isEmpty ? null : message.authorName,
            before: [
              if (origin != null)
                ForwardOriginLine(key: ValueKey('forward-origin-$id'), origin: origin, color: quiet),
            ],
            // references ([res:…] [space:…] [ref:…]) read as links that open what they name, as in the workspace thread
            words: MemberNoteBody(
              body: message.body,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: ink),
              linkColor: ink,
              selfIds: {?selfId},
            ),
            after: [
              ReactionStrip(messageId: id, reactions: marks.reactions[id] ?? const [], onReact: onReact),
            ],
            signs: [
              if (message.noForward) MessageSign(key: ValueKey('context-locked-$id'), Icons.lock_outline),
              if (marks.starred.contains(id)) MessageSign(key: ValueKey('context-starred-$id'), Icons.star),
              if (marks.edited.contains(id)) MessageEdited(key: ValueKey('context-edited-$id'), l10n.messengerEdited),
            ],
            time: ref.watch(appFormatProvider).time(message.createdAt),
            receipt: !mine
                ? null
                : Icon(
                    read ? Icons.done_all : Icons.done,
                    key: ValueKey(read ? 'context-read-$id' : 'context-delivered-$id'),
                    size: 14,
                    semanticLabel: read ? l10n.messengerRead : l10n.messengerDelivered,
                    color: read ? noteReadBlue : quiet,
                  ),
          ),
        ),
      ),
    );
  }
}
