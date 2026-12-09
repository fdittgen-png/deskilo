// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 — my notes in the active workspace (#456) and how many are unread (#539): the bell and the app-icon badge.
// Re-exported by workspace_providers.dart, which every reader imports.

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/storage/note_seen_store.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/member_note.dart';
import 'workspace_core_providers.dart';

part 'member_notes_providers.g.dart';

/// Notes visible to me in the active workspace (#456), newest first —
/// the shell listens and surfaces arrivals as local notifications.
@Riverpod(keepAlive: true)
Future<List<MemberNote>> myNotes(Ref ref) async {
  // #1218 — the repository is watched BEFORE the gap.
  final repository = ref.watch(workspaceRepositoryProvider);
  final workspace = await ref.watch(currentWorkspaceProvider.future);
  if (workspace == null) return const [];
  return repository.fetchMyNotes(workspace.id);
}

/// The ids of my UNREAD received notes (#539): a direct note is unread
/// until its read receipt lands (0105 — stamped when its CONVERSATION
/// opens, 0108); a broadcast has no per-reader server state, so it
/// counts until the Events screen has been opened (the device stamp).
/// Rows bold on it, the bell counts it, the Unread filter shows it.
@Riverpod(keepAlive: true)
Future<Set<String>> unreadNoteIds(Ref ref) async {
  final me = await ref.watch(myMemberProvider.future);
  final notes = await ref.watch(myNotesProvider.future);
  final seen = await ref.watch(noteSeenStoreProvider).readSeen();
  return {
    for (final n in notes)
      if (n.fromMemberId != me?.id &&
          (n.isBroadcast
              ? (seen == null || n.createdAt.isAfter(seen))
              : n.readAt == null))
        n.id,
  };
}

/// Unread member notes (#464, reworked #539): the bell and the
/// app-icon badge count [unreadNoteIds]. Direct notes clear when their
/// conversation is opened; broadcasts when the Events screen is.
@Riverpod(keepAlive: true)
class UnreadNoteCount extends _$UnreadNoteCount {
  @override
  Future<int> build() async =>
      (await ref.watch(unreadNoteIdsProvider.future)).length;

  /// The Events screen was opened — BROADCASTS count as read (they
  /// have no per-reader server state); direct notes stay visibly
  /// unread until their conversation opens (#539).
  Future<void> markAllSeen() async {
    final notes = await ref.read(myNotesProvider.future);
    if (notes.isEmpty) return;
    // Newest first (repository order) — the first entry is the stamp.
    await ref.read(noteSeenStoreProvider).writeSeen(notes.first.createdAt);
    ref
      ..invalidate(unreadNoteIdsProvider)
      ..invalidateSelf();
  }

  /// A conversation was opened: read receipts for THAT exchange only
  /// (0108) — the sender's grey check turns blue, the rows un-bold.
  /// Best-effort — reading messages must never fail on a network blip.
  Future<void> markConversationRead(String fromMemberId) async {
    final me = await ref.read(myMemberProvider.future);
    final workspace = await ref.read(currentWorkspaceProvider.future);
    final notes = await ref.read(myNotesProvider.future);
    final unread = workspace != null &&
        notes.any((n) =>
            n.fromMemberId == fromMemberId &&
            n.toMemberId == me?.id &&
            n.readAt == null);
    if (!unread) return;
    try {
      await ref
          .read(workspaceRepositoryProvider)
          .markMyNotesRead(workspace.id, fromMemberId: fromMemberId);
    } on Object catch (e, st) {
      TraceLogger.instance.error('workspace', 'mark conversation read failed',
          error: e, stackTrace: st);
      return;
    }
    ref
      ..invalidate(myNotesProvider)
      ..invalidate(unreadNoteIdsProvider)
      ..invalidateSelf();
  }
}
