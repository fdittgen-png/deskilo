// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4454 -- a till board of the business, as the server keeps it (till_terminals_v1, migration 0984): which till it
// serves, which board it is, and whether it waits for the owner's approval or is paired. The code that connects a
// board, given once. The port the Devices page reads and acts through.
import 'package:meta/meta.dart' show immutable;

import '../failure/app_failure.dart' show TypedRefusal;
import 'device_code.dart';

enum TillBoardStatus {
  pendingApproval('pending_approval'),
  paired('paired');

  const TillBoardStatus(this.wire);
  final String wire;

  static TillBoardStatus? of(String? wire) => values.where((s) => s.wire == wire).firstOrNull;
}

/// #4472 -- what a board is for: a till sells as a cashier; a price tag shows one item and sells nothing; #4473 a seat
/// display shows one place, free or taken; #4761 a kiosk shows every place of one level, each free or taken.
enum TillBoardPurpose {
  till('till'),
  priceTag('price_tag'),
  seatDisplay('seat_display'),
  kiosk('kiosk');

  const TillBoardPurpose(this.wire);
  final String wire;

  /// A purpose this app does not know reads as a till: the board's own screens decide what it shows.
  static TillBoardPurpose of(String? wire) => values.where((p) => p.wire == wire).firstOrNull ?? till;
}

@immutable
class TillBoard {
  const TillBoard({
    required this.id,
    required this.tillId,
    required this.tillName,
    required this.deviceId,
    required this.profile,
    required this.fingerprint,
    required this.firmware,
    required this.status,
    this.cashierAsked = false,
    this.lease,
    this.pending,
    this.lastSeen,
    this.purpose = TillBoardPurpose.till,
    this.tagItemId,
    this.tagItemName,
    this.place,
  });

  final String id;
  final String tillId;
  final String tillName;
  final String deviceId;

  /// Null for a profile this app does not know (a newer board): shown by its id only.
  final BoardProfile? profile;
  final String fingerprint;
  final String firmware;
  final TillBoardStatus status;

  /// #4517 -- whether the board asks for a cashier now.
  final bool cashierAsked;

  /// #4517 -- who sells on it until when; null when nobody does.
  final TillBoardLease? lease;

  /// #4455 -- the payment the board keeps and has not settled, as it last reported it; null when none.
  final TillBoardPending? pending;

  /// #4455 -- when the server last heard from the board; null when it never did. A time, never a claim that it is online.
  final DateTime? lastSeen;

  /// #4472 -- what the board is for, and for a price tag the item it shows (null until the owner chooses one).
  final TillBoardPurpose purpose;
  final String? tagItemId;
  final String? tagItemName;

  /// #4473 -- for a seat display, the place it shows (null until the owner chooses one, or once it is removed).
  final TillBoardPlace? place;

  /// The same board with another status or lease.
  TillBoard copyWith({TillBoardStatus? status, bool? cashierAsked, TillBoardLease? Function()? lease}) => TillBoard(
    id: id,
    tillId: tillId,
    tillName: tillName,
    deviceId: deviceId,
    profile: profile,
    fingerprint: fingerprint,
    firmware: firmware,
    status: status ?? this.status,
    cashierAsked: cashierAsked ?? this.cashierAsked,
    lease: lease == null ? this.lease : lease(),
    pending: pending,
    lastSeen: lastSeen,
    purpose: purpose,
    tagItemId: tagItemId,
    tagItemName: tagItemName,
    place: place,
  );

  /// The first eight characters of the board's id, as its code and its screen show them.
  String get shortId => deviceId.substring(0, 8).toUpperCase();
}

/// #4473 -- a place of the business a seat display shows: its kind (seat, desk, office or level, the server's words),
/// its id and how the owner reads it (its path on the plan, or the name the server gives).
@immutable
class TillBoardPlace {
  const TillBoardPlace({required this.kind, required this.id, required this.label});

  final String kind;
  final String id;
  final String label;

  /// #4761 -- a level: what a kiosk shows.
  bool get isLevel => kind == 'level';

  @override
  bool operator ==(Object other) => other is TillBoardPlace && other.kind == kind && other.id == id;

  @override
  int get hashCode => Object.hash(kind, id);
}

/// #4517 -- a cashier's lease on a board: who sells on it, until when, and whether it is the reader's own.
@immutable
class TillBoardLease {
  const TillBoardLease({required this.id, required this.memberName, required this.expiresAt, this.mine = false});

  final String id;

  /// The cashier's display name; empty when they set none.
  final String memberName;
  final DateTime expiresAt;
  final bool mine;
}

/// #4455 -- a payment a board keeps and has not settled: the request it sent, the receipt, the amount in minor units as
/// a decimal string (every digit) and since when the server knows it.
@immutable
class TillBoardPending {
  const TillBoardPending({
    required this.requestId,
    required this.receiptId,
    required this.amountMinor,
    required this.currency,
    required this.since,
  });

  final String requestId;
  final String receiptId;
  final String amountMinor;
  final String currency;
  final DateTime since;

  /// The first eight characters of the receipt, as the board's screen shows a request.
  String get shortReceipt => receiptId.substring(0, 8).toUpperCase();
}

/// #4517 -- why a board was not authorized, in the edge function's and the server's words.
enum TillBoardAuthorizeRefusal { notAllowed, noRequest, notPaired, signIn, notConfigured, uncertain }

class TillBoardAuthorizeRefused implements TypedRefusal {
  const TillBoardAuthorizeRefused(this.reason);
  final TillBoardAuthorizeRefusal reason;

  @override
  String toString() => 'TillBoardAuthorizeRefused($reason)';
}

/// The code the owner gives a board: valid until [expiresAt], once.
@immutable
class TillBoardCode {
  const TillBoardCode({required this.id, required this.code, required this.expiresAt});

  final String id;
  final String code;
  final DateTime expiresAt;
}

/// Why the server refused a board command, in the contract's words.
enum TillBoardRefusal { notAllowed, scope, proof, used, pending, item, place }

class TillBoardRefused implements TypedRefusal {
  const TillBoardRefused(this.reason);
  final TillBoardRefusal reason;

  @override
  String toString() => 'TillBoardRefused($reason)';
}

abstract interface class TillBoardPort {
  /// The boards waiting or paired, newest first.
  Future<List<TillBoard>> boards(String workspaceId);

  /// A code for the board [scanned] names (its id and its secret's hash, read from its QR code), for [tillId].
  Future<TillBoardCode> code(String workspaceId, String tillId, DeviceCode scanned);

  /// Withdraws a code not yet used; false when it was used or had expired.
  Future<bool> cancelCode(String codeId);

  /// Approves a waiting board when [fingerprint] is the one it shows.
  Future<void> approve(String boardId, String fingerprint);

  /// Revokes a board; false when it was revoked already.
  Future<bool> revoke(String boardId);

  /// #4472 -- makes [boardId] a till, or the price tag of [itemId]; false when the board was removed already. Throws
  /// [TillBoardRefused] (`item` for an item this business does not sell).
  Future<bool> setPurpose(String boardId, TillBoardPurpose purpose, {String? itemId});

  /// #4473 -- makes [boardId] the seat display of [place]; false when the board was removed already. Throws
  /// [TillBoardRefused] (`place` for a place this business does not have).
  Future<bool> setPlace(String boardId, TillBoardPlace place);

  /// #4761 -- makes [boardId] the kiosk of [level] (a place of kind `level`); false when the board was removed already.
  /// Throws [TillBoardRefused] (`place` for a level this business does not have).
  Future<bool> setKiosk(String boardId, TillBoardPlace level);

  /// #4517 -- the paired boards, for whom may sell: whether each asks for a cashier and who sells on it.
  Future<List<TillBoard>> cashierBoards(String workspaceId);

  /// #4517 -- the signed-in person sells on [boardId] from now on, as themselves; the lease's end. Throws
  /// [TillBoardAuthorizeRefused].
  Future<DateTime> authorize(String boardId);

  /// #4517 -- ends a lease, the person's own or, for the owner, anyone's; false when it had ended already.
  Future<bool> endLease(String leaseId);
}
