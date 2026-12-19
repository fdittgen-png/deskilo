import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import '../../directory/domain/messenger.dart';
// SPDX-License-Identifier: AGPL-3.0-or-later

/// A short member-to-member notification (#456, migration 0089).
/// [toMemberId] null = broadcast to all admins incl. the owner.
class MemberNote implements SystemStamped {
  const MemberNote({
    required this.id,
    required this.workspaceId,
    required this.fromMemberId,
    required this.toMemberId,
    required this.body,
    required this.createdAt,
    this.readAt,
    this.conversationId,
    this.noForward = false,
    this.forwardedFrom,
    this.notice,
    this.system = SystemColumns.none,
  });

  /// #992 — the server's stamp on this row.
  @override
  final SystemColumns system;

  factory MemberNote.fromRow(Map<String, dynamic> row) => MemberNote(
        system: SystemColumns.fromRow(row),
        id: row['id'] as String,
        workspaceId: row['workspace_id'] as String,
        fromMemberId: row['from_member_id'] as String,
        toMemberId: row['to_member_id'] as String?,
        body: row['body'] as String? ?? '',
        createdAt: DateTime.parse(row['created_at'] as String).toUtc(),
        readAt: row['read_at'] == null
            ? null
            : DateTime.parse(row['read_at'] as String).toUtc(),
        conversationId: row['conversation_id'] as String?,
        // #1824 — absent on a server older than the messenger batch.
        noForward: row['no_forward'] == true,
        forwardedFrom: ForwardOrigin.fromJson(row['forwarded_from']),
        notice: MessageNotice.fromJson(row['notice']),
      );

  final String id;
  final String workspaceId;
  final String fromMemberId;
  final String? toMemberId;
  final String body;
  final DateTime createdAt;

  /// When the DIRECT recipient read it (0105); null = delivered only.
  /// Broadcasts have many readers and never carry a read stamp.
  final DateTime? readAt;

  /// The thread this belongs to (#687, migration 0125).
  ///
  /// Null on two kinds of row and both are real: every pre-0125 note,
  /// and the admin BROADCAST, which is a fan-out to whoever is an admin
  /// at read time rather than a conversation. Neither has a thread to
  /// open, so a search result for one must not offer to.
  final String? conversationId;

  /// #1824 — the author locked it against forwarding.
  final bool noForward;

  /// #1824 — where a forwarded copy came from; null on an original.
  final ForwardOrigin? forwardedFrom;

  /// #1824 — a system line (a forward, a screenshot), not a message.
  final MessageNotice? notice;

  bool get isBroadcast => toMemberId == null;
}

/// Rules shared with `send_member_note` (0089); pinned by test.
abstract final class MemberNoteRules {
  static const int maxLength = 500;
}

// #5153 -- the order of a conversation, the one the server pages in: by time, then by id, so two messages with the
// same time are never lost at a page's edge.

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
