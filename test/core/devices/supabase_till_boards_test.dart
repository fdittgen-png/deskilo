// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4455 -- a board of till_terminals_v1 as the app reads it: the payment it keeps and has not settled, with every digit
// of its amount and since when (migration 1061), or none.
import 'package:deskilo/core/devices/data/supabase_device_boards.dart';
import 'package:deskilo/core/devices/device_board.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _row({
  Object? pending,
  Object? lastSeen,
  Map<String, Object?> more = const {},
}) => {
  'id': 'b1',
  'till_id': 't1',
  'till_name': 'Front counter',
  'device_id': '22222222-2222-4222-8222-222222222222',
  'board_profile': 'lcdwiki_e32r40t_v1',
  'fingerprint': 'CD34-EF56',
  'firmware': '1.0.4',
  'status': 'paired',
  'cashier_asked': false,
  'lease': null,
  'pending': pending,
  'last_seen_at': lastSeen,
  ...more,
};

void main() {
  test('a board that keeps a payment: its request, receipt, every digit of its amount and since when', () {
    final b = SupabaseTillBoards.boardOf(
      _row(
        pending: {
          'request_id': '00000000-0000-4000-8000-000000000701',
          'receipt_id': 'd3e0c4a1-0000-4000-8000-000000000801',
          'amount_minor': '9007199254740993',
          'currency': 'EUR',
          'since': '2026-12-03T09:15:00Z',
        },
      ),
    )!;
    final p = b.pending!;
    expect(
      [p.requestId, p.amountMinor, p.currency, p.shortReceipt],
      [
        '00000000-0000-4000-8000-000000000701',
        '9007199254740993',
        'EUR',
        'D3E0C4A1',
      ],
    );
    expect(p.since, DateTime.utc(2026, 12, 3, 9, 15));
  });

  test('a board that keeps none', () {
    expect(SupabaseTillBoards.boardOf(_row())!.pending, isNull);
  });

  test('when the server last heard from a board, or that it never did', () {
    expect(
      SupabaseTillBoards.boardOf(_row(lastSeen: '2026-12-03T09:15:00Z'))!
          .lastSeen,
      DateTime.utc(2026, 12, 3, 9, 15),
    );
    expect(SupabaseTillBoards.boardOf(_row())!.lastSeen, isNull);
  });
  test('#4472 a price tag and the item it shows; a row without a purpose is a till', () {
    final tag = SupabaseTillBoards.boardOf(
      _row(
        more: {
          'purpose': 'price_tag',
          'tag_item_id': 'i1',
          'tag_item_name': 'Espresso',
        },
      ),
    )!;
    expect(
      (tag.purpose, tag.tagItemId, tag.tagItemName),
      (TillBoardPurpose.priceTag, 'i1', 'Espresso'),
    );
    expect(SupabaseTillBoards.boardOf(_row())!.purpose, TillBoardPurpose.till);
    expect(
      SupabaseTillBoards.boardOf(_row(more: {'purpose': 'a_later_purpose'}))!
          .purpose,
      TillBoardPurpose.till,
    );
  });
  test('#4473 a seat display and the place it shows; a row without a place has none', () {
    final b = SupabaseTillBoards.boardOf(
      _row(
        more: {
          'purpose': 'seat_display',
          'place_kind': 'seat',
          'place_id': 's1',
          'place_name': 'Window seat',
        },
      ),
    )!;
    expect(
      (b.purpose, b.place?.kind, b.place?.id, b.place?.label),
      (TillBoardPurpose.seatDisplay, 'seat', 's1', 'Window seat'),
    );
    expect(
      SupabaseTillBoards.boardOf(_row(more: {'purpose': 'seat_display'}))!
          .place,
      isNull,
    );
  });
}
