// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5153 (was #5159) -- the inbox's search reaches into the messages: under
// the conversations whose title or last message match, the older messages of
// the selected workspace that hold the words, each opening the conversation
// it is in. The search follows once typing pauses; a search that failed is
// said with Try again, never shown as "nothing found".
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/debouncer.dart';
import '../../../../core/ui/me_kit/me_entry.dart';
import '../../../../core/ui/me_kit/me_face.dart';
import '../../../../core/ui/me_kit/me_says.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../workspace/domain/member_note.dart';
import '../../../workspace/domain/member_note_refs.dart';
import '../../../workspace/providers/conversation_providers.dart';
import '../../../workspace/providers/workspace_providers.dart';

class InboxMessageMatches extends ConsumerStatefulWidget {
  const InboxMessageMatches({
    super.key,
    required this.query,
    required this.conversationsMatched,
    required this.onOpen,
  });

  /// The search field's text, as typed.
  final String query;

  /// Whether a conversation above matched: without one and without a
  /// message, this says that nothing was found.
  final bool conversationsMatched;

  /// Opens the conversation a found message is in.
  final ValueChanged<String> onOpen;

  @override
  ConsumerState<InboxMessageMatches> createState() => _InboxMessageMatchesState();
}

class _InboxMessageMatchesState extends ConsumerState<InboxMessageMatches> {
  final _debounce = Debouncer();

  /// What the server is asked: the field's text once typing paused.
  String _asked = '';

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(InboxMessageMatches old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query) _follow();
  }

  void _follow() => _debounce.run(() {
        if (mounted) setState(() => _asked = widget.query.trim());
      });

  @override
  void dispose() {
    _debounce.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_asked.isEmpty) return const SizedBox.shrink();
    return AsyncReadBody<List<MemberNote>>.part(
      key: const ValueKey('inbox-message-matches'),
      value: ref.watch(messageSearchProvider(_asked)),
      onRetry: () => ref.invalidate(messageSearchProvider(_asked)),
      retryKey: const ValueKey('inbox-message-matches-retry'),
      data: (found) => _found(context, found),
    );
  }

  Widget _found(BuildContext context, List<MemberNote> found) {
    final l10n = context.l10n, t = MeTokens.of(context), text = Theme.of(context).textTheme;
    if (found.isEmpty) {
      return widget.conversationsMatched
          ? const SizedBox.shrink()
          : MeNothing(
              key: const ValueKey('inbox-message-matches-none'),
              icon: Icons.search_off_rounded,
              text: l10n.messageSearchNothing,
            );
    }
    // Names are labels: one not read yet is left blank.
    final names = ref.watch(memberNamesProvider).value, format = appFormatOf(context);
    final business = ref.watch(currentWorkspaceProvider).value?.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeHeading(l10n.messagesTitle),
        for (final note in found)
          MeEntry(
            key: ValueKey('inbox-message-match-${note.id}'),
            hue: business == null ? null : t.sourceHueOf(business),
            face: MeFace.person(names?[note.fromMemberId] ?? ''),
            title: names?[note.fromMemberId] ?? '',
            corner: Text(
              format.dates(DateShape.date).format(format.wall(note.createdAt)),
              style: text.bodySmall?.copyWith(color: t.secondaryText),
            ),
            lines: [
              // #821 -- labels, never raw reference tokens.
              Text(
                notePlainText(note.body, words: ref.watch(noteWordsShownProvider)),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.bodyMedium?.copyWith(color: t.text),
              ),
            ],
            // A note without a conversation (an admin broadcast) has no thread to open.
            onTap: switch (note.conversationId) {
              final id? => () => widget.onOpen(id),
              null => null,
            },
          ),
      ],
    );
  }
}
