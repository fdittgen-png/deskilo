// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3293 — who the fake's conversations and notes are for: the rules of
// my_conversations, send_conversation_message (0313) and
// can_read_member_note, applied to whoever the Demo persona is.
import 'package:deskilo/features/workspace/domain/conversation.dart';
import 'package:deskilo/features/workspace/domain/member_note.dart';

import 'demo_feature_gate.dart';
import 'demo_workspace_domain.dart' show WorkspaceFeature;
import 'fake_conversations.dart';
import 'messenger/demo_messenger_domain.dart' show MessageContextKind;

extension DemoConversationVisibility on FakeConversations {
  /// #3293 — [c] as my_conversations answers the signed-in member, or
  /// null when they are not in it now: its roster's current people (a
  /// direct thread with no roster is its two people, read off its
  /// messages), with the other person of a direct thread the one who is
  /// not me. A thread the fake was given no roster and no message for
  /// stays listed, as the suite seeds them.
  Conversation? asSeenByMe(Conversation c) {
    final me = myMember.id;
    final people = currentPeople(c.id);
    if (people == null) return c;
    if (!people.contains(me)) return null;
    if (c.isGroup || c.otherMemberId != me) return c;
    // The opener's row names me as the other person: I see the opener.
    return Conversation(
      id: c.id,
      kind: c.kind,
      lastAt: c.lastAt,
      otherMemberId: people.firstWhere((id) => id != me, orElse: () => me),
      lastBody: c.lastBody,
      lastFromMemberId: c.lastFromMemberId,
      unread: c.lastFromMemberId == me ? 0 : c.unread,
      participantCount: c.participantCount,
      pinnedAt: c.pinnedAt,
      muted: c.muted,
      archivedAt: c.archivedAt,
    );
  }

  /// The people of [conversationId] who have not left it (at [at], when
  /// given: who was in it then), or null when the fake knows neither its
  /// roster nor, for a direct thread, any message of it.
  Set<String>? currentPeople(String conversationId, {DateTime? at}) {
    final roster = participants[conversationId];
    if (roster != null) {
      return {
        for (final p in roster)
          if (p.leftAt == null || (at != null && p.leftAt!.isAfter(at)))
            p.memberId,
      };
    }
    final direct = conversations.any(
      (c) => c.id == conversationId && !c.isGroup,
    );
    final people = {
      if (direct)
        for (final n
            in conversationMessages[conversationId] ??
                const <MemberNote>[]) ...[n.fromMemberId, ?n.toMemberId],
    };
    return people.isEmpty ? null : people;
  }

  bool mayReadNote(MemberNote n) {
    final me = myMember.id;
    if (n.fromMemberId == me) return true;
    final conversation = n.conversationId;
    if (conversation != null) {
      // can_read_member_note: a participant who had not left when it was
      // written; a thread the fake knows nothing of stays readable.
      final people = currentPeople(conversation, at: n.createdAt);
      return people == null || people.contains(me) || n.toMemberId == me;
    }
    if (n.toMemberId == me) return true;
    return n.toMemberId == null && (myMember.isAdmin || myMember.isOwner);
  }

  /// What the messenger asks this business before words go along to WhatsApp: those of one of its conversations, and whether
  /// it lets messages be passed on.
  ({Map<String, String> Function(String) words, bool Function() passesOn}) get wordsForWhatsapp => (
    words: wordsToTakeAlong,
    passesOn: () => demoFeatureRefusal(this, WorkspaceFeature.messageForwarding) == null,
  );

  /// The words of the messages in conversation [id] the signed-in member may take along to WhatsApp: those they may read whose
  /// author did not keep them back.
  Map<String, String> wordsToTakeAlong(String id) => {
    for (final n in conversationMessages[id] ?? const <MemberNote>[])
      if (n.notice == null && !n.noForward && mayReadNote(n)) n.id: n.body,
  };

  /// #4839 — this space's conversations as `my_inbox` lists them for the
  /// signed-in member: one row per thread they are in, with its newest
  /// message they may read and the messages to them still unread, so a
  /// thread one persona writes in is in both personas' lists.
  List<Map<String, Object?>> inboxRowsAsSeenByMe(
    String workspaceId,
    String workspaceName,
    Map<String, String> names,
  ) => [
    for (final c in conversations)
      if (asSeenByMe(c) case final seen?) _inboxRow(seen, workspaceId, workspaceName, names),
  ];

  Map<String, Object?> _inboxRow(
    Conversation c,
    String workspaceId,
    String workspaceName,
    Map<String, String> names,
  ) {
    final me = myMember.id;
    final readable = [
      for (final n in conversationMessages[c.id] ?? const <MemberNote>[])
        if (mayReadNote(n)) n,
    ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final last = readable.lastOrNull;
    return {
      'context_kind': MessageContextKind.space.wire,
      'context_id': c.id,
      'workspace_id': workspaceId,
      'workspace_name': workspaceName,
      'title': c.isGroup ? c.title ?? '' : names[c.otherMemberId] ?? '',
      'last_body': last?.body ?? c.lastBody,
      'last_at': (last?.createdAt ?? c.lastAt).toUtc().toIso8601String(),
      'unread': readable.where((n) => n.toMemberId == me && n.readAt == null).length,
    };
  }
}
