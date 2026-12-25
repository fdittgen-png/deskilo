// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/me_kit/me_entry.dart';
import '../../../../core/ui/me_kit/me_face.dart';
import '../../../../core/ui/me_kit/me_page.dart';
import '../../../../core/ui/me_kit/me_says.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../workspace/domain/member_note_refs.dart';
import '../../../workspace/providers/recorded_note_words.dart';
import '../../providers/message_marks_providers.dart';

/// My bookmarked messages, across every conversation (0382).
class StarredMessagesScreen extends ConsumerWidget {
  const StarredMessagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final starred = ref.watch(starredMessagesProvider);
    final format = ref.watch(appFormatProvider);
    return MePage(
      key: const ValueKey('starred-messages'),
      title: l10n.messengerStarred,
      child: switch (starred) {
        AsyncData(value: final rows) when rows.isEmpty => MeNothing(
          key: const ValueKey('starred-empty'),
          icon: Icons.star_outline,
          text: l10n.messengerNoStarred,
        ),
        AsyncData(value: final rows) => ListView(
          padding: const EdgeInsets.only(bottom: MeSpace.s6),
          children: [
            for (final m in rows)
              MeEntry(
                key: ValueKey('starred-${m.messageId}'),
                face: m.authorName.isEmpty ? null : MeFace.person(m.authorName),
                title: m.authorName.isEmpty ? m.contextLabel : m.authorName,
                corner: Text(format.dateTime(m.sentAt), style: Theme.of(context).textTheme.bodySmall),
                lines: [
                  Text(
                    notePreview(m.body, max: 200, words: ref.watch(noteWordsShownProvider)),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: MeTokens.of(context).text),
                  ),
                  if (m.authorName.isNotEmpty && m.contextLabel.isNotEmpty) Text(m.contextLabel),
                ],
              ),
          ],
        ),
        AsyncError(:final error) => Align(
          alignment: Alignment.topCenter,
          child: ReadFailureBanner(
            error: error,
            retryKey: const ValueKey('starred-retry'),
            onRetry: () => ref.invalidate(starredMessagesProvider),
          ),
        ),
        _ => const LoadingView(),
      },
    );
  }
}
