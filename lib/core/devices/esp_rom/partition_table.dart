// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5257 -- a board's partition table (ESP-IDF's, at 0x8000): what lies where in its flash. Read from a package before it
// is written and from the board before an update or a repair, whose images fit only the layout the board has. An entry is
// 32 bytes (AA 50, type, subtype, offset, size, a name of 16 bytes, flags); EB EB marks the MD5 of the entries before it,
// and the first erased entry ends the table.
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;

/// Where every board keeps its table, and its longest length.
const int partitionTableOffset = 0x8000;
const int partitionTableSize = 0xc00;

/// One part of the flash: [type] 0 is a program, 1 is data.
typedef FlashPartition = ({String name, int type, int subtype, int offset, int size});

const int _entry = 32, _nameAt = 12, _nameBytes = 16;
const int _appType = 0;
const int _appAlign = 0x10000, _dataAlign = 0x1000;

class PartitionTable {
  const PartitionTable._(this.entries);

  final List<FlashPartition> entries;

  /// The table [bytes] begin with; null when they hold none, or one whose MD5 is not its entries'.
  static PartitionTable? read(Uint8List bytes) {
    final entries = <FlashPartition>[];
    for (var at = 0; at + _entry <= bytes.length; at += _entry) {
      final e = Uint8List.sublistView(bytes, at, at + _entry);
      final d = ByteData.sublistView(e);
      switch (d.getUint16(0)) {
        case 0xffff:
          return entries.isEmpty ? null : PartitionTable._(entries);
        case 0xebeb:
          final of = md5.convert(Uint8List.sublistView(bytes, 0, at)).bytes;
          if (!Iterable<int>.generate(of.length).every((i) => of[i] == e[_entry - of.length + i])) return null;
        case 0xaa50:
          final name = e.sublist(_nameAt, _nameAt + _nameBytes).takeWhile((b) => b != 0).toList();
          entries.add((
            name: latin1.decode(name),
            type: e[2],
            subtype: e[3],
            offset: d.getUint32(4, Endian.little),
            size: d.getUint32(8, Endian.little),
          ));
        default:
          return null;
      }
    }
    return entries.isEmpty ? null : PartitionTable._(entries);
  }

  /// The part called [name]; null when the table has none.
  FlashPartition? named(String name) => entries.where((p) => p.name == name).firstOrNull;

  /// Whether the program written at [offset] has a part of its own there.
  FlashPartition? programAt(int offset) => entries.where((p) => p.type == _appType && p.offset == offset).firstOrNull;

  /// Whether a flash of [flashSize] bytes can hold the table: each part begins on its boundary (64 KiB for a program,
  /// 4 KiB for data) after the table itself, none shares a byte with another, and the last ends inside the flash.
  bool fits(int flashSize) {
    final sorted = [...entries]..sort((a, b) => a.offset.compareTo(b.offset));
    var end = partitionTableOffset + _dataAlign;
    for (final p in sorted) {
      final align = p.type == _appType ? _appAlign : _dataAlign;
      if (p.offset % align != 0 || p.size <= 0 || p.offset < end) return false;
      end = p.offset + p.size;
    }
    return end <= flashSize;
  }

  /// Whether [other] puts the same parts in the same places.
  bool same(PartitionTable other) =>
      entries.length == other.entries.length &&
      Iterable<int>.generate(entries.length).every((i) => entries[i] == other.entries[i]);
}
