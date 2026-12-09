// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The context thread's messages, newest at the bottom, with "Load earlier" above the oldest while a full page
// says there may be more. #4746 -- apart from the context thread's state.
import 'package:flutter/material.dart';

import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../domain/message_marks.dart';
import '../../../domain/messenger.dart';
import '../context_bubble.dart';

class ContextThreadList extends StatelessWidget {
  const ContextThreadList({
    super.key,
    required this.rows,
    required this.view,
    required this.actions,
  });

  /// Newest first: the list is reversed.
  final List<ContextMessage> rows;

  /// [more]: "Load earlier" is offered; [loadingEarlier]: it is under way.
  final ({bool more, bool loadingEarlier, MessageMarks marks, String? selfId}) view;

  final ({
    void Function(ContextMessage oldest) loadEarlier,
    void Function(ContextMessage message) open,
    void Function(ContextMessage message, String emoji) react,
  }) actions;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (rows.isEmpty) {
      return Center(
        child: Text(l10n.applicationNoMessages, key: const ValueKey('context-thread-empty')),
      );
    }
    return ListView.builder(
      key: const ValueKey('context-thread-list'),
      reverse: true,
      padding: AppSpacing.mdAll,
      itemCount: rows.length + (view.more ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == rows.length) {
          return Center(
            child: TextButton.icon(
              key: const ValueKey('context-load-earlier'),
              onPressed: view.loadingEarlier ? null : () => actions.loadEarlier(rows.last),
              icon: const Icon(Icons.history, size: 18),
              label: Text(l10n.conversationLoadEarlier),
            ),
          );
        }
        final message = rows[index];
        return ContextBubble(
          message: message,
          onActions: message.isNotice ? null : () => actions.open(message),
          marks: view.marks,
          onReact: message.isNotice ? null : (emoji) => actions.react(message, emoji),
          selfId: view.selfId,
        );
      },
    );
  }
}
