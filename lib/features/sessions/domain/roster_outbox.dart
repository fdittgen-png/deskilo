// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5254 -- the roster's attendance commands kept on the device while they cannot be sent: a check-in, a mark of who did not
// come, a no-show booked again. Each keeps the request id it was first sent with (1097 answers a request id once), the
// owner it was made by (installation, account, business) and, for a check-in, the request id of its correction (1178) should
// it arrive after the attendance closed. Ids only: no person's name, no copy of a row, no device time.
library;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// Who a queued command belongs to: the installation's host, the signed-in account and the business. A command is only
/// ever sent by the same owner; any other owner neither sends nor sees it.
@immutable
class RosterOutboxOwner {
  const RosterOutboxOwner({required this.installation, required this.account, required this.workspaceId});

  final String installation;
  final String account;
  final String workspaceId;

  bool owns(RosterOutboxEntry e) =>
      e.installation == installation && e.account == account && e.workspaceId == workspaceId;
}

/// What a queued command does.
enum RosterOutboxAct {
  checkIn('in'),
  notCome('out'),
  bookAgain('back');

  const RosterOutboxAct(this.wire);

  final String wire;

  static RosterOutboxAct? of(String? wire) => values.where((a) => a.wire == wire).firstOrNull;
}

/// Where a queued command stands: [unsent] waits for the connection; [needsReview] was delivered after the attendance
/// closed and became one late check-in for the validators (1178).
enum RosterOutboxMark {
  unsent('unsent'),
  needsReview('review');

  const RosterOutboxMark(this.wire);

  final String wire;

  static RosterOutboxMark? of(String? wire) => values.where((m) => m.wire == wire).firstOrNull;
}

/// One queued roster command.
@immutable
class RosterOutboxEntry {
  const RosterOutboxEntry({
    required this.requestId,
    required this.correctionId,
    required this.act,
    required this.bookingId,
    required this.sessionId,
    required this.installation,
    required this.account,
    required this.workspaceId,
    this.mark = RosterOutboxMark.unsent,
  });

  /// Null for an entry this app cannot read (a newer version's): it is kept as it is, never sent.
  static RosterOutboxEntry? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final r = JsonReader.of(json, context: 'roster_outbox');
    final act = RosterOutboxAct.of(r.stringOrNull('act'));
    final mark = RosterOutboxMark.of(r.stringOrNull('mark'));
    final ids = [
      for (final k in const ['request_id', 'correction_id', 'booking_id', 'session_id', 'installation', 'account', 'workspace_id'])
        r.stringOrNull(k),
    ];
    if (act == null || mark == null || ids.contains(null)) return null;
    return RosterOutboxEntry(
      requestId: ids[0]!,
      correctionId: ids[1]!,
      act: act,
      bookingId: ids[2]!,
      sessionId: ids[3]!,
      installation: ids[4]!,
      account: ids[5]!,
      workspaceId: ids[6]!,
      mark: mark,
    );
  }

  /// The request id the command was first sent with; every delivery sends it again.
  final String requestId;

  /// The request id of the late check-in a check-in becomes when it arrives after the attendance closed.
  final String correctionId;
  final RosterOutboxAct act;
  final String bookingId;
  final String sessionId;
  final String installation;
  final String account;
  final String workspaceId;
  final RosterOutboxMark mark;

  RosterOutboxEntry marked(RosterOutboxMark next) => RosterOutboxEntry(
    requestId: requestId,
    correctionId: correctionId,
    act: act,
    bookingId: bookingId,
    sessionId: sessionId,
    installation: installation,
    account: account,
    workspaceId: workspaceId,
    mark: next,
  );

  Map<String, Object?> toJson() => {
    'request_id': requestId,
    'correction_id': correctionId,
    'act': act.wire,
    'booking_id': bookingId,
    'session_id': sessionId,
    'installation': installation,
    'account': account,
    'workspace_id': workspaceId,
    'mark': mark.wire,
  };
}

/// Where the queue is kept: one text on the device. Tests keep it in memory.
abstract interface class RosterOutboxStore {
  Future<String?> read();
  Future<void> write(String? text);
}

/// What a delivery did: [sent] answered, [review] became late check-ins to review, [refused] the server turned down (a
/// cancelled place, a right taken away), [waiting] still not sent.
@immutable
class RosterDelivery {
  const RosterDelivery({this.sent = 0, this.review = 0, this.refused = 0, this.waiting = 0});

  final int sent;
  final int review;
  final int refused;
  final int waiting;
}
