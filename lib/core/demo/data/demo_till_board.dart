// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466, #4454 -- the Demo business's till boards, in memory for the session: the ideaspark board at the front counter,
// paired, as its QR code reads (the board the firmware's host test pins). A code made in the Demo is given and
// withdrawn like the server's; no board presents it, so it connects nothing.
import 'package:meta/meta.dart' show visibleForTesting;

import '../../devices/device_board.dart';
import '../../devices/device_code.dart';
import '../../settings/setting_defaults.g.dart';
import '../demo_names.dart';
import '../seed/demo_space_seed.dart' show DemoSpace;
import 'demo_stock_registry.dart';

/// #4455 -- how long ago the seeded front board took the payment it keeps.
const Duration _pendingAge = Duration(minutes: 20);

/// #4455 -- how long ago the server last heard from the seeded front board.
const Duration _contactAge = Duration(minutes: 2);

/// #4472 -- the Demo's price tag: a second board at the front counter, showing the gift basket.
const _priceTagBoardId = 'demo-board-tag';

/// #4473 -- the Demo's seat display: a third board, showing the studio's second seat.
const _seatBoardId = 'demo-board-seat';

/// The place the Demo's seat display shows, as the plan names it (the Demo's data, like its item names).
const _seatPlaceName = 'First floor › Studio › Team desk › S2';

/// The QR code the Demo's till board shows (the tests scan it).
@visibleForTesting
const demoTillBoardQr =
    'deskilo-device:v1?id=11111111-1111-4111-8111-111111111111&board=ideaspark_st7789_v1&fw=1.0.3&fp=AB12-CD34'
    '&h=ab12cd3400000000000000000000000000000000000000000000000000000000';

class DemoTillBoards implements TillBoardPort {
  DemoTillBoards({required this._now});

  /// The clock of whoever asks: in the Demo its own day, never the machine's.
  final DateTime Function() _now;
  final _boards = <String, TillBoard>{};
  final _codes = <String, DateTime>{};
  var _next = 0;

  /// The front counter's board, paired, and its price tag (#4472).
  void seed() {
    _seedTag();
    _seedSeat();
    final scanned = readDeviceCode(demoTillBoardQr);
    if (scanned is! DeviceCodeOk) return;
    _boards['demo-board-front'] = TillBoard(
      id: 'demo-board-front',
      tillId: 'demo-till-front',
      tillName: DemoNames.of(DemoName.frontCounter), // #4819
      deviceId: scanned.code.id!,
      profile: scanned.code.profile,
      fingerprint: scanned.code.fingerprint!,
      firmware: scanned.code.firmware ?? '',
      status: TillBoardStatus.paired,
      lastSeen: _now().subtract(_contactAge), // #4455 -- the simulated board was last heard a moment ago
      cashierAsked: true, // #4517 -- the simulated board asks for a cashier from the start
      // #4455 -- and keeps one payment it has not settled: Remove names it, and a code for another till waits for it
      pending: TillBoardPending(
        requestId: '00000000-0000-4000-8000-000000004455',
        receiptId: 'd3e0c4a1-0000-4000-8000-000000004455',
        amountMinor: '1250',
        currency: 'EUR',
        since: _now().subtract(_pendingAge),
      ),
    );
  }

  /// #4472 -- the price tag beside the front counter's board, paired and showing one item.
  void _seedTag() => _boards[_priceTagBoardId] = TillBoard(
    id: _priceTagBoardId,
    tillId: 'demo-till-front',
    tillName: DemoNames.of(DemoName.frontCounter), // #4819
    deviceId: '22222222-2222-4222-8222-222222222222',
    profile: BoardProfile.ideaspark,
    fingerprint: 'EF56-AB78',
    firmware: '1.0.3',
    status: TillBoardStatus.paired,
    lastSeen: _now().subtract(_contactAge),
    purpose: TillBoardPurpose.priceTag,
    tagItemId: 'demo-item-basket',
    tagItemName: DemoNames.of(DemoName.giftBasket), // #4819
  );

  /// #4473 -- a seat display bound to the studio's second seat; the owner may move it to another place on the plan.
  void _seedSeat() => _boards[_seatBoardId] = TillBoard(
    id: _seatBoardId,
    tillId: 'demo-till-front',
    tillName: DemoNames.of(DemoName.frontCounter), // #4819
    deviceId: '33333333-3333-4333-8333-333333333333',
    profile: BoardProfile.ideaspark,
    fingerprint: 'CD90-EF12',
    firmware: '1.0.3',
    status: TillBoardStatus.paired,
    lastSeen: _now().subtract(_contactAge),
    purpose: TillBoardPurpose.seatDisplay,
    place: TillBoardPlace(kind: 'seat', id: DemoSpace.studioSeats.last, label: _seatPlaceName),
  );

  @override
  Future<bool> setPlace(String boardId, TillBoardPlace place) async {
    final b = _boards[boardId];
    if (b == null) return false;
    if (b.pending != null) throw const TillBoardRefused(TillBoardRefusal.pending);
    _boards[boardId] = _with(b, purpose: TillBoardPurpose.seatDisplay, place: place);
    return true;
  }

  @override
  Future<bool> setKiosk(String boardId, TillBoardPlace level) async {
    final b = _boards[boardId];
    if (b == null) return false;
    if (!level.isLevel) throw const TillBoardRefused(TillBoardRefusal.place);
    if (b.pending != null) throw const TillBoardRefused(TillBoardRefusal.pending);
    _boards[boardId] = _with(b, purpose: TillBoardPurpose.kiosk, place: level);
    return true;
  }

  /// [b] for another purpose: a board that is not a till asks for no cashier, and its lease ends.
  TillBoard _with(TillBoard b, {required TillBoardPurpose purpose, String? itemId, TillBoardPlace? place}) => TillBoard(
    id: b.id,
    tillId: b.tillId,
    tillName: b.tillName,
    deviceId: b.deviceId,
    profile: b.profile,
    fingerprint: b.fingerprint,
    firmware: b.firmware,
    status: b.status,
    cashierAsked: purpose == TillBoardPurpose.till && b.cashierAsked,
    lease: purpose == TillBoardPurpose.till ? b.lease : null,
    pending: b.pending,
    lastSeen: b.lastSeen,
    purpose: purpose,
    tagItemId: itemId,
    tagItemName: itemId == null ? null : DemoStockRegistry.catalogue[itemId]?.$1 ?? itemId,
    place: place,
  );

  @override
  Future<bool> setPurpose(String boardId, TillBoardPurpose purpose, {String? itemId}) async {
    final b = _boards[boardId];
    if (b == null) return false;
    if ((purpose == TillBoardPurpose.till) != (itemId == null)) throw const TillBoardRefused(TillBoardRefusal.item);
    if (purpose == TillBoardPurpose.priceTag && b.pending != null) {
      throw const TillBoardRefused(TillBoardRefusal.pending);
    }
    _boards[boardId] = _with(b, purpose: purpose, itemId: itemId);
    return true;
  }

  @override
  Future<List<TillBoard>> boards(String workspaceId) async => List.unmodifiable(_boards.values.toList().reversed);

  @override
  Future<TillBoardCode> code(String workspaceId, String tillId, DeviceCode scanned) async {
    if (!scanned.connectable) throw const TillBoardRefused(TillBoardRefusal.proof);
    if (_boards.values.any((b) => b.deviceId == scanned.id && b.pending != null && b.tillId != tillId)) {
      throw const TillBoardRefused(TillBoardRefusal.pending);
    }
    final id = 'demo-code-${_next++}';
    final expires = _now().add(const Duration(minutes: SettingDefaults.counterTerminalPairMinutes));
    _codes[id] = expires;
    const alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
    final digits = [for (var i = 0; i < 12; i++) alphabet[(id.hashCode >> (i % 6) * 5 ^ i * 7) & 31]].join();
    return TillBoardCode(
      id: id,
      code: '${digits.substring(0, 4)}-${digits.substring(4, 8)}-${digits.substring(8)}',
      expiresAt: expires,
    );
  }

  @override
  Future<bool> cancelCode(String codeId) async {
    final expires = _codes.remove(codeId);
    return expires != null && expires.isAfter(_now());
  }

  @override
  Future<void> approve(String boardId, String fingerprint) async {
    final b = _boards[boardId];
    if (b == null || b.status != TillBoardStatus.pendingApproval) throw const TillBoardRefused(TillBoardRefusal.used);
    if (fingerprint.trim().toUpperCase() != b.fingerprint) throw const TillBoardRefused(TillBoardRefusal.proof);
    _boards[boardId] = b.copyWith(status: TillBoardStatus.paired);
  }

  @override
  Future<bool> revoke(String boardId) async {
    return _boards.remove(boardId) != null;
  }

  /// #4517 -- the paired boards, as whom may sell reads them: an ended lease is nobody's.
  @override
  Future<List<TillBoard>> cashierBoards(String workspaceId) async => [
    for (final b in _boards.values)
      // #4472 -- a price tag sells nothing
      if (b.status == TillBoardStatus.paired && b.purpose == TillBoardPurpose.till)
        if (b.lease != null && !b.lease!.expiresAt.isAfter(_now())) b.copyWith(lease: () => null) else b,
  ];

  @override
  Future<DateTime> authorize(String boardId) async {
    final b = _boards[boardId];
    if (b == null || b.status != TillBoardStatus.paired) throw const TillBoardAuthorizeRefused(TillBoardAuthorizeRefusal.notPaired);
    if (!b.cashierAsked) throw const TillBoardAuthorizeRefused(TillBoardAuthorizeRefusal.noRequest);
    final until = _now().add(const Duration(minutes: SettingDefaults.counterTerminalOperatorMinutes));
    _boards[boardId] = b.copyWith(cashierAsked: false, lease: () => TillBoardLease(id: 'demo-lease-${_next++}', memberName: '', expiresAt: until, mine: true));
    return until;
  }

  @override
  Future<bool> endLease(String leaseId) async {
    for (final b in _boards.values) {
      if (b.lease?.id == leaseId) {
        _boards[b.id] = b.copyWith(cashierAsked: true, lease: () => null); // the simulated board asks again
        return true;
      }
    }
    return false;
  }
}
