// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The conversation's messages, newest in view (the list is reversed, so it stays there when the keyboard opens);
// on a hub thread a date separator where the day changes, so the bubbles carry the time alone (#821), and the
// "Load earlier" row above the oldest. #4746 -- apart from the thread's state.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/format_controller.dart';
import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../../../core/time/clock.dart';
import '../../../domain/member_note.dart';
import '../conversation_day_separator.dart';

class ConversationMessageList extends ConsumerWidget {
  const ConversationMessageList({
    super.key,
    required this.messages,
    required this.hub,
    required this.earlierRow,
    required this.bubbleOf,
  });

  /// Oldest first.
  final List<MemberNote> messages;

  /// #821 — the messaging hub: date separators between days.
  final bool hub;

  /// "Load earlier" (or its progress) above the oldest message; null when none is offered.
  final Widget? earlierRow;
  final Widget Function(MemberNote note) bubbleOf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (messages.isEmpty) {
      return Center(
        child: Text(context.l10n.conversationEmpty, style: Theme.of(context).textTheme.bodySmall),
      );
    }
    final earlier = earlierRow;
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
      itemCount: messages.length + (earlier != null ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == messages.length) return earlier!;
        final i = messages.length - 1 - index;
        return _messageAt(context, ref, i);
      },
    );
  }

  /// The message at [i], behind a date separator where the day changes.
  Widget _messageAt(BuildContext context, WidgetRef ref, int i) {
    final note = messages[i];
    final bubble = bubbleOf(note);
    final previous = i > 0 ? messages[i - 1] : null;
    final format = appFormatOf(context);
    if (!hub || (previous != null && sameLocalDay(format, previous.createdAt, note.createdAt))) return bubble;
    return Column(children: [
      ConversationDaySeparator(day: format.wall(note.createdAt), today: ref.read(clockProvider).now()),
      bubble,
    ]);
  }
}
