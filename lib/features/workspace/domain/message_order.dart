// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5153 -- the order of a workspace conversation: by time, then by id, the
// order the server pages in. Two messages with the same time are never lost
// at a page's edge, and the pages a thread holds are joined by id, so a
// message is shown once and none slides out between them. No widget, no
// provider.
import 'member_note.dart';

/// The messages a page of a conversation holds: the newest page, and each
/// older one asked for.
const conversationPageSize = 200;

/// [a] before [b] in a thread: the older first, and by id when the time is
/// the same.
int compareMessages(MemberNote a, MemberNote b) {
  final byTime = a.createdAt.compareTo(b.createdAt);
  return byTime != 0 ? byTime : a.id.compareTo(b.id);
}

/// Whether [note] comes before the cursor ([at], [id]): an older page asks
/// for these. Without an id, the time alone (an older app's cursor).
bool comesBefore(MemberNote note, DateTime at, String? id) =>
    note.createdAt.isBefore(at) ||
    (id != null && note.createdAt.isAtSameMomentAs(at) && note.id.compareTo(id) < 0);

/// The thread as shown: the older pages a thread loaded and its newest page,
/// each message once (the newest page's copy wins: it carries the read
/// receipts), in order.
List<MemberNote> mergeMessagePages(Iterable<MemberNote> older, List<MemberNote> newest) {
  final byId = <String, MemberNote>{
    for (final n in older) n.id: n,
    for (final n in newest) n.id: n,
  };
  return byId.values.toList()..sort(compareMessages);
}

/// The messages of the [previous] newest page that the [next] one no longer
/// holds because newer ones pushed them out: older than the next page's
/// first. Only a page that was full ([limit]) can push one out; a message
/// gone from a page that was not full was removed, not pushed.
List<MemberNote> slidOutOfNewest(List<MemberNote> previous, List<MemberNote> next, {required int limit}) {
  if (previous.length < limit || next.isEmpty) return const [];
  final first = next.first;
  final kept = {for (final n in next) n.id};
  return [
    for (final n in previous)
      if (!kept.contains(n.id) && compareMessages(n, first) < 0) n,
  ];
}
