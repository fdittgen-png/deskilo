// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The conversation's composer: the quoted message (#798), @mentions of the group's members, the hub's draft that
// survives leaving the thread, and the messenger's frame around it (#2556); an announcement-only group says only
// its admins post (0383). #4746 -- apart from the thread's state.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../providers/conversation_providers.dart';
import '../../../providers/workspace_providers.dart';
import '../composer_frame.dart';
import '../member_note_composer.dart';

class ConversationComposerSection extends ConsumerWidget {
  const ConversationComposerSection({
    super.key,
    required this.conversationId,
    required this.frame,
    required this.quote,
    required this.view,
    required this.onSend,
  });

  final String conversationId;

  /// The messenger's draft and delivery rules around the composer (#2556); null: the plain composer.
  final ComposerFrame? frame;

  /// The message the next send quotes, and how the chip's close button clears it.
  final ({({String id, String preview})? quoted, VoidCallback cancel}) quote;

  /// [hub]: compact, with a draft kept per conversation; [closed]: only admins post; [seedBody]: the reference
  /// the message is about (#622).
  final ({bool hub, bool closed, List<({String id, String name})> mentions, String? seedBody}) view;

  final Future<bool> Function(String body) onSend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (view.closed) {
      return Padding(
        padding: AppSpacing.lgAll,
        child: Text(
          context.l10n.groupPostingClosed,
          key: const ValueKey('group-posting-closed'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }
    final hub = view.hub;
    Widget note(String? seed, ValueChanged<String>? onChanged, Future<bool> Function(String body) send) =>
        MemberNoteComposer(
          key: const ValueKey('conversation-thread-member-note-composer'),
          autofocus: false,
          seedBody: seed,
          onChanged: onChanged,
          compact: hub,
          mentionCandidates: view.mentions,
          mentionTokens: ref.watch(messageMentionsOnProvider),
          quoted: quote.quoted,
          onCancelQuote: quote.cancel,
          onSend: send,
        );
    final frame = this.frame;
    return Padding(
      padding: const EdgeInsets.only(left: AppSpacing.lg, right: AppSpacing.lg, bottom: AppSpacing.lg),
      child: frame != null
          ? frame(onSend, note)
          : note(
              (hub ? ref.read(conversationDraftsProvider)[conversationId] : null) ?? view.seedBody,
              hub ? (t) => ref.read(conversationDraftsProvider.notifier).set(conversationId, t) : null,
              onSend,
            ),
    );
  }
}
