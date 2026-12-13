// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- the board's settings partition (ESP-IDF's NVS, format version 2) built by the app, byte for byte as ESP-IDF's
// own nvs_partition_gen.py builds it from a CSV of one namespace and its string values, so the app writes a board's
// settings over USB with the same loader that writes its firmware: no script, no change to the firmware.
//
// A page is 4 KiB: a 32-byte header (state, sequence, version, CRC), a 32-byte bitmap of its 126 entries (2 bits each),
// then the entries of 32 bytes. A string is a header entry (namespace, type 0x21, span, key, length, the data's CRC)
// followed by its bytes and a NUL over as many entries as they take. The last page of the partition is kept empty.
import 'dart:convert';
import 'dart:typed_data';

import 'package:meta/meta.dart' show visibleForTesting;

const int _page = 4096, _entry = 32, _maxEntries = 126, _firstEntry = 64, _bitmap = 32;
const int _active = 0xFFFFFFFE, _full = 0xFFFFFFFC, _version2 = 0xFE;
const int _typeU8 = 0x01, _typeString = 0x21, _chunkAny = 0xFF;

/// The longest key the partition holds (15 bytes and its NUL).
const int _keyMax = 15;

/// The longest string value a format-2 entry holds, its NUL included.
const int _stringMax = 4000;

/// The settings partition of [size] bytes (a multiple of 4 KiB, at least two pages) holding [values] as strings in
/// [namespace], in their order. Throws [ArgumentError] for a key or value that does not fit, or values that need more pages.
Uint8List nvsStringPartition({required String namespace, required List<(String, String)> values, required int size}) {
  if (size % _page != 0 || size < 2 * _page) throw ArgumentError.value(size, 'size', 'not a whole number of pages');
  final w = _NvsWriter(size ~/ _page)..primitiveU8(0, namespace, 1);
  for (final (key, value) in values) {
    w.string(1, key, value);
  }
  return w.close();
}

class _NvsWriter {
  _NvsWriter(this._pages) {
    _newPage();
  }

  final int _pages;
  final BytesBuilder _done = BytesBuilder(copy: false);
  late Uint8List _buf;
  int _used = 0, _seq = -1;

  void _newPage() {
    if (_seq >= 0) {
      final d = ByteData.sublistView(_buf);
      if (d.getUint32(0, Endian.little) == _active) d.setUint32(0, _full, Endian.little);
      _done.add(_buf);
    }
    _seq++;
    // the last page stays empty: the board needs it to move entries when it rewrites one
    if (_seq >= _pages - 1) throw ArgumentError('the values need more pages than the partition has');
    _buf = Uint8List(_page)..fillRange(0, _page, 0xff);
    _used = 0;
    ByteData.sublistView(_buf, 0, 32)
      ..setUint32(0, _active, Endian.little)
      ..setUint32(4, _seq, Endian.little)
      ..setUint8(8, _version2)
      ..setUint32(28, nvsCrc32(_buf.sublist(4, 28)), Endian.little);
  }

  Uint8List _header(int ns, int type, int span, String key) {
    final k = utf8.encode(key);
    if (k.isEmpty || k.length > _keyMax) throw ArgumentError.value(key, 'key', 'not 1 to $_keyMax bytes');
    return Uint8List(_entry)
      ..fillRange(0, _entry, 0xff)
      ..[0] = ns
      ..[1] = type
      ..[2] = span
      ..[3] = _chunkAny
      ..fillRange(8, 24, 0)
      ..setRange(8, 8 + k.length, k);
  }

  void _seal(Uint8List e) =>
      ByteData.sublistView(e).setUint32(4, nvsCrc32([...e.sublist(0, 4), ...e.sublist(8, 32)]), Endian.little);

  void _put(List<int> bytes, int entries) {
    _buf.setRange(_firstEntry + _entry * _used, _firstEntry + _entry * _used + bytes.length, bytes);
    for (var i = 0; i < entries; i++) {
      final bit = _used * 2;
      _buf[_bitmap + bit ~/ 8] &= ~(1 << (bit & 7)) & 0xff;
      _used++;
    }
  }

  void primitiveU8(int ns, String key, int value) {
    if (_used >= _maxEntries) _newPage();
    final e = _header(ns, _typeU8, 1, key)..[24] = value;
    _seal(e);
    _put(e, 1);
  }

  void string(int ns, String key, String value) {
    final data = [...utf8.encode(value), 0];
    if (data.length > _stringMax) throw ArgumentError.value(key, 'value', 'longer than $_stringMax bytes');
    final dataEntries = (data.length + 31) ~/ 32;
    // as the generator does: a string that would reach the page's last entry starts a new page
    if (_used >= _maxEntries || _used + dataEntries + 1 >= _maxEntries) _newPage();
    final e = _header(ns, _typeString, dataEntries + 1, key);
    ByteData.sublistView(e)
      ..setUint16(24, data.length, Endian.little)
      ..setUint32(28, nvsCrc32(data), Endian.little);
    _seal(e);
    _put(e, 1);
    _put(data, dataEntries);
  }

  Uint8List close() {
    _done.add(_buf);
    // the pages after the last one used are left erased, the last of them kept for the board
    for (var i = _seq + 1; i < _pages; i++) {
      _done.add(Uint8List(_page)..fillRange(0, _page, 0xff));
    }
    return _done.takeBytes();
  }
}

final List<int> _table = List.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

@visibleForTesting
/// The CRC the partition's checks use: zlib's crc32 seeded with 0xFFFFFFFF, as ESP-IDF's generator computes it.
int nvsCrc32(List<int> data) {
  // zlib.crc32(data, 0xFFFFFFFF) runs the standard CRC-32 from a register of 0
  var c = 0;
  for (final b in data) {
    c = _table[(c ^ b) & 0xff] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}
