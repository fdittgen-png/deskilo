// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5153 -- the pages of history a conversation thread holds beside its
// newest page: the older pages asked for with "Load earlier", and the
// messages newer ones pushed out of the newest page while the thread was
// open. Shown with the newest page, each message once and in order; a page
// that could not be read is kept as its failure, so the thread says so and
// offers it again.
import 'package:flutter/material.dart';

import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../../../core/ui/async_read_body.dart' show ReadFailureBanner;
import '../../../../../core/ui/kit/progress_mark.dart';
import '../../../domain/member_note.dart';
import '../../../domain/message_order.dart';

/// Reads the page older than the cursor, oldest first.
typedef EarlierPageRead = Future<List<MemberNote>> Function(DateTime before, String beforeId);

class ConversationPages {
  final Map<String, MemberNote> _older = {};

  /// A page is being read.
  bool loading = false;

  /// An older page came back empty: there is nothing before.
  bool exhausted = false;

  /// The last read of an older page failed: what it failed with.
  Object? failure;

  /// The thread as shown, the newest page included.
  List<MemberNote> shown(List<MemberNote> newest) => mergeMessagePages(_older.values, newest);

  /// The newest page was read again: the messages it no longer holds because newer ones pushed them out stay shown.
  void newestChanged(List<MemberNote>? previous, List<MemberNote> next) {
    if (previous == null) return;
    for (final n in slidOutOfNewest(previous, next, limit: conversationPageSize)) {
      _older[n.id] = n;
    }
  }

  /// Reads the page before the oldest message shown; [loading] is set before the read starts. A failure is thrown to
  /// the caller, which traces it and keeps it as [failure].
  Future<void> loadEarlier(List<MemberNote> newest, EarlierPageRead read) async {
    if (loading || exhausted) return;
    final oldest = shown(newest).firstOrNull;
    if (oldest == null) return;
    loading = true;
    failure = null;
    try {
      final page = await read(oldest.createdAt, oldest.id);
      for (final n in page) {
        _older[n.id] = n;
      }
      exhausted = page.isEmpty;
    } finally {
      loading = false;
    }
  }

  /// #5153 -- whether a message landed while the thread was open: the newest message is another one than before.
  /// The first answer of the page is the thread being opened (read when it opens), not a message landing.
  static bool landed(List<MemberNote>? previous, List<MemberNote>? next) {
    if (previous == null || next == null || next.isEmpty) return false;
    return next.last.id != previous.lastOrNull?.id;
  }
}

/// The row above the oldest message shown: "Load earlier", the progress of the read, or the read that failed with Try
/// again (#5153; what is shown stays where it is).
class EarlierPageRow extends StatelessWidget {
  const EarlierPageRow({super.key, required this.pages, required this.onLoad});

  final ConversationPages pages;
  final VoidCallback onLoad;

  @override
  Widget build(BuildContext context) {
    final failure = pages.failure;
    return Center(
      child: pages.loading
          ? const Padding(padding: EdgeInsets.all(AppSpacing.sm), child: ProgressMark())
          : failure != null
          ? ReadFailureBanner(
              key: const ValueKey('conversation-earlier-failed'),
              error: failure,
              retryKey: const ValueKey('conversation-earlier-retry'),
              onRetry: onLoad,
            )
          : TextButton.icon(
              key: const ValueKey('conversation-load-earlier'),
              onPressed: onLoad,
              icon: const Icon(Icons.history, size: 18),
              label: Text(context.l10n.conversationLoadEarlier),
            ),
    );
  }
}
