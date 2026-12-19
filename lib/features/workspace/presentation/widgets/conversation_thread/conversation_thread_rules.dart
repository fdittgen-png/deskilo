// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the conversation thread's rules, apart from its state: when an older page may be asked for, who may be
// mentioned and is named, who may post in a group, and whose name a bubble carries. No widget, no provider.
import '../../../domain/conversation.dart';
import '../../../domain/message_order.dart' show conversationPageSize;

/// The newest page holds this many messages when it is full (one fewer still counts as full).
const _pageSize = conversationPageSize;

/// #821 — "Load earlier" is offered on a hub thread whose newest page is full, until a page comes back empty.
bool offersEarlierPage({required bool hub, required int newest, required bool exhausted, required bool loading}) =>
    hub && !exhausted && newest >= _pageSize - 1 && !loading;

/// A group's active members other than me, by name: who can be @mentioned (nameless ones are left out).
List<({String id, String name})> mentionCandidates(
  List<ConversationParticipant> roster, {
  required String? myId,
  required Map<String, String> names,
}) => [
      for (final p in roster)
        if (p.isActive && p.memberId != myId && (names[p.memberId] ?? '').isNotEmpty)
          (id: p.memberId, name: names[p.memberId]!),
    ];

/// The names a bubble highlights as mentions: every participant with a name.
Set<String> mentionedNames(List<ConversationParticipant> participants, Map<String, String> names) => {
      for (final p in participants)
        if ((names[p.memberId] ?? '').isNotEmpty) names[p.memberId]!,
    };

/// 0383 — an announcement-only group: only its active admins post; a direct conversation is open to both.
bool postingClosedFor(List<ConversationParticipant> roster,
        {required bool isGroup, required bool announceOnly, required String? myId}) =>
    isGroup && announceOnly && !roster.any((p) => p.memberId == myId && p.isAdmin && p.isActive);

/// A GROUP bubble names its sender; a direct one, and my own, do not.
String? senderNameOf(String fromMemberId, {required bool isGroup, required String? myId, required Map<String, String> names}) =>
    isGroup && fromMemberId != myId ? names[fromMemberId] : null;

/// The header's title: a group's own (or the word for a group), the other member's name (or the word for an
/// unknown member); nothing before the conversation is read.
String conversationTitle(Conversation? conversation, Map<String, String> names,
        {required String group, required String unknown}) =>
    conversation == null
        ? ''
        : conversation.isGroup
            ? (conversation.title ?? group)
            : (names[conversation.otherMemberId] ?? unknown);
