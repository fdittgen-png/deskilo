// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../../../core/data/server_names.dart';
import '../domain/conversation.dart';
import '../domain/member_note.dart';
import 'conversation_send.dart';

/// The conversation half of the workspace repository (#687, #2597 W1): a
/// mixin composed into `SupabaseWorkspaceRepository`.
///
/// A mixin rather than a second repository, because it is not a second
/// repository: these are workspace methods that happen to be about
/// messaging, and splitting them behind their own interface would make
/// every caller decide which of two objects to ask. It lives in its own
/// FILE because supabase_workspace_repository.dart was at its length
/// budget, and "everything about conversations" is a real boundary
/// rather than an arbitrary cut.
mixin SupabaseConversations {
  /// The client, provided by the class this is mixed into.
  ///
  /// A mixin cannot see a private field of its host, so the host exposes
  /// one getter rather than every method here taking a client parameter
  /// it would only pass straight through.
  SupabaseClient get conversationClient;

    Future<List<Conversation>> fetchConversations(
    String workspaceId, {
    bool includeArchived = false,
  }) async {
    final rows = await conversationClient.rpc<dynamic>(
      'my_conversations',
      params: {
        'p_workspace_id': workspaceId,
        'p_include_archived': includeArchived,
      },
    );
    return [
      for (final row in (rows as List? ?? const []))
        Conversation.fromRow(Map<String, dynamic>.from(row as Map)),
    ];
  }

    Future<String> openDirectConversation(
    String workspaceId, {
    required String otherMemberId,
  }) async =>
      (await conversationClient.rpc<dynamic>('direct_conversation', params: {
        'p_workspace_id': workspaceId,
        'p_other_member_id': otherMemberId,
      }))
          .toString();

    Future<String> createGroupConversation(
    String workspaceId, {
    required String title,
    required List<String> memberIds,
  }) async =>
      (await conversationClient.rpc<dynamic>('create_group_conversation', params: {
        'p_workspace_id': workspaceId,
        'p_title': title,
        'p_member_ids': memberIds,
      }))
          .toString();

    Future<List<ConversationParticipant>> fetchParticipants(
    String conversationId,
  ) async {
    final rows = await fetchAllPages(table: 'conversation_participants', build: () => conversationClient.from('conversation_participants')
        .select()
        .eq('conversation_id', conversationId)
        .order('joined_at', ascending: true)
        .order('member_id', ascending: true));
    return [
      for (final row in rows)
        ConversationParticipant.fromRow(Map<String, dynamic>.from(row)),
    ];
  }

    Future<void> addParticipant(String conversationId, String memberId) =>
      conversationClient.rpc<void>('add_conversation_participant', params: {
        'p_conversation_id': conversationId,
        'p_member_id': memberId,
      });

    Future<void> removeParticipant(String conversationId, String memberId) =>
      conversationClient.rpc<void>('remove_conversation_participant', params: {
        'p_conversation_id': conversationId,
        'p_member_id': memberId,
      });

    Future<void> leaveConversation(String conversationId) =>
      conversationClient.rpc<void>('leave_conversation', params: {
        'p_conversation_id': conversationId,
      });

    Future<void> setConversationMeta(
    String conversationId, {
    String? title,
    String? avatarPath,
  }) =>
      conversationClient.rpc<void>('set_conversation_meta', params: {
        'p_conversation_id': conversationId,
        'p_title': title,
        'p_avatar_path': avatarPath,
      });

    // #5153 -- with a request id, a send repeated after a lost answer is written once.
    Future<void> sendConversationMessage(String conversationId, String body, {String? requestId}) =>
      sendConversationOnce((name, params) => conversationClient.rpc<void>(name, params: params),
          conversationId: conversationId, body: body, requestId: requestId);

    Future<List<MemberNote>> fetchConversationMessages(
    String conversationId, {
    int limit = 200,
    DateTime? before,
    String? beforeId,
  }) async {
    // #821 — the NEWEST page, not the whole history: a thread of a
    // thousand messages used to be fetched on every rebuild. Older
    // pages come through [before]; the caller keeps them.
    var query = conversationClient
        .from(ServerTable.memberNotes)
        .select()
        .eq('conversation_id', conversationId);
    if (before != null) {
      // #5153 -- by time, then by id, as the page is ordered: a message of the same time as the cursor is on one page.
      final at = '"${before.toUtc().toIso8601String()}"';
      query = beforeId == null
          ? query.lt('created_at', before.toUtc().toIso8601String())
          : query.or('created_at.lt.$at,and(created_at.eq.$at,id.lt.$beforeId)');
    }
    final rows = await query
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .limit(limit);
    return [
      for (final row in rows.reversed)
        MemberNote.fromRow(Map<String, dynamic>.from(row)),
    ];
  }

    Future<void> setConversationPrefs(
    String conversationId, {
    bool? pinned,
    bool? muted,
    bool? archived,
  }) =>
      conversationClient.rpc<void>('set_conversation_prefs', params: {
        'p_conversation_id': conversationId,
        'p_pinned': pinned,
        'p_muted': muted,
        'p_archived': archived,
      });

    Future<void> markConversationUnread(String conversationId) =>
      conversationClient.rpc<void>('mark_conversation_unread', params: {
        'p_conversation_id': conversationId,
      });

    Future<void> markConversationRead(String conversationId) =>
      conversationClient.rpc<void>('mark_conversation_read', params: {
        'p_conversation_id': conversationId,
      });

    Future<List<MemberNote>> searchMessages(
    String workspaceId,
    String query,
  ) async {
    final trimmed = query.trim();
    // A blank search is not "everything" — it is nothing yet. Returning
    // the whole history would make the results list flash the entire
    // workspace between keystrokes.
    if (trimmed.isEmpty) return const [];
    final rows = await conversationClient
        .from(ServerTable.memberNotes)
        .select()
        .eq('workspace_id', workspaceId)
        // 'simple' matches the index built in 0125; a different config
        // here would silently fall back to a sequential scan.
        .textSearch('body', _prefixQuery(trimmed), config: 'simple')
        .order('created_at', ascending: false)
        .limit(100);
    return [
      for (final row in rows)
        MemberNote.fromRow(Map<String, dynamic>.from(row)),
    ];
  }

  /// Turns typed words into a prefix tsquery: `mee tom` -> `mee:* & tom:*`.
  ///
  /// Prefix matching is what makes search feel live — nobody finishes a
  /// word before expecting results. Punctuation is stripped rather than
  /// escaped because a stray `&` or `!` in a search box is a typo, not
  /// an operator someone meant.
  static String _prefixQuery(String input) => input
      .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
      .where((word) => word.isNotEmpty)
      .map((word) => '$word:*')
      .join(' & ');

  // ── the pre-#687 note methods ───────────────────────────────────────
  //
  // They live here because they are the SAME feature: a note is a
  // message, and `send_member_note` is still what an admin broadcast
  // uses. Leaving them behind would have split messaging across two
  // files by nothing more than the date they were written.

    Future<void> sendMemberNote(
    String workspaceId, {
    required String? toMemberId,
    required String body,
  }) async {
    await conversationClient.rpc<void>('send_member_note', params: {
      'p_workspace_id': workspaceId,
      'p_to_member_id': toMemberId,
      'p_body': body,
    });
  }


    Future<void> deleteMemberNote(String noteId) async {
    await conversationClient.from(ServerTable.memberNotes).delete().eq('id', noteId);
  }


    Future<void> markMyNotesRead(String workspaceId,
      {String? fromMemberId}) async {
    await conversationClient.rpc<void>('mark_member_notes_read', params: {
      'p_workspace_id': workspaceId,
      'p_from_member_id': ?fromMemberId,
    });
  }


    Future<List<MemberNote>> fetchMyNotes(String workspaceId) async {
    final rows = await conversationClient
        .from(ServerTable.memberNotes)
        .select()
        .eq('workspace_id', workspaceId)
        .order('created_at', ascending: false)
        .limit(30);
    return rows.map(MemberNote.fromRow).toList();
  }
}
