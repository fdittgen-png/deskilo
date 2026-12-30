// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The context thread's messages, newest at the bottom under the day they were written, with "Load earlier" above the oldest
// while a full page says there may be more. #4746 -- apart from the context thread's state.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/format_controller.dart';
import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/time/clock.dart';
import '../../../../../core/ui/me_kit/me_says.dart';
import '../../../../../core/ui/me_kit/me_tokens.dart';
import '../../../../workspace/presentation/widgets/conversation_day_separator.dart';
import '../../../../workspace/presentation/widgets/message_tile.dart' show followsMessage;
import '../../../domain/message_marks.dart';
import '../../../domain/messenger.dart';
import '../context_bubble.dart';

class ContextThreadList extends ConsumerWidget {
  const ContextThreadList({
    super.key,
    required this.rows,
    required this.view,
    required this.actions,
  });

  /// Newest first: the list is reversed.
  final List<ContextMessage> rows;

  /// [more]: "Load earlier" is offered; [loadingEarlier]: it is under way; [color]: the business it takes place in;
  /// [named]: several people may write, so that a message says who did.
  final ({bool more, bool loadingEarlier, MessageMarks marks, String? selfId, Color? color, bool named}) view;

  final ({
    void Function(ContextMessage oldest) loadEarlier,
    void Function(ContextMessage message) open,
    void Function(ContextMessage message, String emoji) react,
  }) actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    if (rows.isEmpty) {
      return MeNothing(
        key: const ValueKey('context-thread-empty'),
        icon: Icons.chat_bubble_outline_rounded,
        text: l10n.applicationNoMessages,
      );
    }
    return ListView.builder(
      key: const ValueKey('context-thread-list'),
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4, vertical: MeSpace.s2),
      itemCount: rows.length + (view.more ? 1 : 0),
      itemBuilder: (context, index) => index == rows.length
          ? Center(
              child: TextButton.icon(
                key: const ValueKey('context-load-earlier'),
                onPressed: view.loadingEarlier ? null : () => actions.loadEarlier(rows.last),
                icon: const Icon(Icons.history, size: MeSpace.s5),
                label: Text(l10n.conversationLoadEarlier),
              ),
            )
          : _message(context, ref, index),
    );
  }

  /// The message at [index], under its day where that begins.
  Widget _message(BuildContext context, WidgetRef ref, int index) {
    final message = rows[index], older = index + 1 < rows.length ? rows[index + 1] : null;
    final format = ref.watch(appFormatProvider);
    final newDay = older == null || !sameLocalDay(format, older.createdAt, message.createdAt);
    final bubble = ContextBubble(
      message: message,
      onActions: message.isNotice ? null : () => actions.open(message),
      marks: view.marks,
      onReact: message.isNotice ? null : (emoji) => actions.react(message, emoji),
      selfId: view.selfId,
      color: view.color,
      named: view.named,
      follows:
          !newDay &&
          !older.isNotice &&
          older.mine == message.mine &&
          followsMessage(
            author: message.authorName,
            at: message.createdAt,
            before: older.authorName,
            beforeAt: older.createdAt,
          ),
    );
    if (!newDay) return bubble;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConversationDaySeparator(
          day: format.wall(message.createdAt),
          today: format.wall(ref.watch(realClockProvider).now()),
        ),
        bubble,
      ],
    );
  }
}
