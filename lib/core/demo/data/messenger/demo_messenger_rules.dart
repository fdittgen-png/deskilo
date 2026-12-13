// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the Demo messenger's rules as pure functions: where a message lives, what a forward lock or a group's
// details change, which conversation an inbox row names. No state here: the book (demo_messenger_book.dart) holds it.
import 'demo_messenger_domain.dart';

/// Where a context's messages are kept: `<context kind>|<context id>`.
String demoThreadKey(MessageContextKind kind, String id) =>
    '${kind.targetWire}|$id';

/// The thread and the position of [messageId], or null when no thread holds it.
({String key, int index})? demoFindMessage(
  Map<String, List<ContextMessage>> threads,
  String messageId,
) {
  for (final entry in threads.entries) {
    final index = entry.value.indexWhere((m) => m.id == messageId);
    if (index >= 0) return (key: entry.key, index: index);
  }
  return null;
}

/// [m] with its forward lock set to [locked], everything else kept.
ContextMessage demoWithForwardLock(ContextMessage m, {required bool locked}) =>
    ContextMessage(
      id: m.id,
      kind: m.kind,
      body: m.body,
      mine: m.mine,
      authorName: m.authorName,
      createdAt: m.createdAt,
      readAt: m.readAt,
      noForward: locked,
      forwardedFrom: m.forwardedFrom,
      notice: m.notice,
    );

/// The group [id] as [g] with the details its admin changed; what is not given stays.
AccountGroupInfo demoGroupWithMeta(
  String id,
  AccountGroupInfo g, {
  String? title,
  String? description,
  bool? announceOnly,
}) => AccountGroupInfo(
  id: id,
  title: title ?? g.title,
  description: description ?? g.description,
  announceOnly: announceOnly ?? g.announceOnly,
  memberCount: g.memberCount,
  iAmAdmin: g.iAmAdmin,
);

/// The title the inbox shows for the conversation [contextId], or null when no row names it.
String? demoInboxTitle(Iterable<Map<String, Object?>> rows, String contextId) =>
    rows
        .where((r) => r['context_id'] == contextId)
        .map((r) => r['title'] as String? ?? '')
        .firstOrNull;

/// The conversation the inbox keeps with [recipient], or the recipient itself when none is open yet.
String demoConversationWith(
  Iterable<Map<String, Object?>> rows,
  String recipient,
) =>
    rows
        .where((r) => r['peer_id'] == recipient)
        .map((r) => r['context_id'] as String)
        .firstOrNull ??
    recipient;

/// A workspace conversation's flags, set where given.
void demoApplyFlags(
  Map<String, Object?> row, {
  bool? pinned,
  bool? muted,
  bool? archived,
}) {
  if (pinned != null) row['pinned'] = pinned;
  if (muted != null) row['muted'] = muted;
  if (archived != null) row['archived'] = archived;
}

/// The inbox row a new inquiry to [workspace] opens.
Map<String, Object?> demoInquiryRow(
  String workspace,
  String id,
  String body,
  DateTime at, {
  String? name,
  int unread = 0,
}) => {
  'context_kind': MessageContextKind.inquiryOut.wire,
  'context_id': id,
  'workspace_id': workspace,
  // 0572: an inquiry is titled with the space's name, and names its space.
  'title': name ?? workspace,
  'workspace_name': name ?? '',
  'last_body': body,
  'last_at': at.toIso8601String(),
  'unread': unread,
};
