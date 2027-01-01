// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5257 -- what a board holds that no server may know yet, read from the board itself before an install lays its flash
// out anew: its identity, a payment it sent and has not settled (the `attempts` part, firmware/till/main/pending.c and
// device.c) and its sales journal. The parts are found by the board's own table, so a board of an older layout is read
// where that layout keeps them. A board never written, or one holding another maker's program, holds nothing of this
// app; one that cannot be read is unknown, never taken for empty.
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;

import 'esp_rom_loader.dart';
import 'nvs_read.dart';
import 'partition_table.dart';

/// How a board's flash is laid out now.
enum BoardLayout {
  /// Never written: erased where its table would be.
  blank,

  /// A table that reads back.
  known,

  /// Something is there and it is no table.
  unreadable,
}

/// What a board holds of its own. [boardId] is the id it names itself by.
typedef BoardHeld = ({bool identity, bool payment, bool sales, bool unknown, String? boardId});

const BoardHeld _nothing = (identity: false, payment: false, sales: false, unknown: false, boardId: null);
const BoardHeld _unknown = (identity: false, payment: false, sales: false, unknown: true, boardId: null);

/// A board's table as read: its layout, and the table of a known one.
typedef BoardTable = ({BoardLayout layout, PartitionTable? table});

/// The table in [bytes], the board's flash from [partitionTableOffset].
BoardTable boardTableIn(Uint8List bytes) => switch (PartitionTable.read(bytes)) {
  final table? => (layout: BoardLayout.known, table: table),
  null when _blank(bytes) => (layout: BoardLayout.blank, table: null),
  null => (layout: BoardLayout.unreadable, table: null),
};

bool _blank(Uint8List bytes) => bytes.every((b) => b == 0xff);

String _erasedMd5(int size) => md5.convert(Uint8List(size)..fillRange(0, size, 0xff)).toString();

extension BoardHeldRead on EspRomLoader {
  Future<BoardTable> boardTable() async => boardTableIn(await readFlash(partitionTableOffset, partitionTableSize));

  /// What the board laid out as [board] holds.
  Future<BoardHeld> held(BoardTable board) async {
    final table = board.table;
    if (table == null) return board.layout == BoardLayout.blank ? _nothing : _unknown;
    final attempts = table.named('attempts');
    // another maker's program: it has no such part, and nothing of this app
    if (attempts == null) return _nothing;
    final kept = NvsValues.read(await readFlash(attempts.offset, attempts.size));
    final journal = table.named('journal');
    // the board itself compares the whole journal with an erased one: reading it back takes minutes
    final sales = journal != null && await flashMd5(journal.offset, journal.size) != _erasedMd5(journal.size);
    if (kept == null) return (identity: false, payment: false, sales: sales, unknown: true, boardId: null);
    return (
      identity: kept.holds('device', 'secret'),
      payment: kept.holds('pay', 'attempt'),
      sales: sales,
      unknown: false,
      boardId: kept.string('device', 'id'),
    );
  }
}
