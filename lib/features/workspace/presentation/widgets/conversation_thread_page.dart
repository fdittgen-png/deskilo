// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import 'conversation_thread.dart';

/// #821 — the thread as a route: its own Scaffold, the header in the
/// app bar, the composer pinned to the bottom above the keyboard.
class ConversationThreadPage extends StatelessWidget {
  const ConversationThreadPage({super.key, required this.conversationId});

  final String conversationId;

  @override
  Widget build(BuildContext context) => Scaffold(
        key: const ValueKey('conversation-page'),
        body: SafeArea(
          child: ConversationThread(
            conversationId: conversationId,
            asPage: true,
          ),
        ),
      );
}
