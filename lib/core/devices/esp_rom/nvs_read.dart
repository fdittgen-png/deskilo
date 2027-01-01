// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5257 -- which values a board's own key-value partition (ESP-IDF's NVS, format version 2) still holds, read back before
// an install that would lose them. Only the names are read, and a string when asked for one: no secret is taken out of a
// board. A partition that is not wholly readable is said so: what a board may hold is never taken for nothing.
import 'dart:convert';
import 'dart:typed_data';

import 'nvs_image.dart' show nvsCrc32;

const int _page = 4096, _entry = 32, _entries = 126, _firstEntry = 64, _bitmap = 32;
const int _erased = 0xffffffff, _active = 0xfffffffe, _full = 0xfffffffc, _freeing = 0xfffffff8;
const int _written = 2;
const int _typeU8 = 0x01, _typeString = 0x21;

/// The keys of a partition by namespace, and its strings.
class NvsValues {
  const NvsValues._(this._keys, this._strings);

  final Set<(String, String)> _keys;
  final Map<(String, String), String> _strings;

  bool holds(String namespace, String key) => _keys.contains((namespace, key));

  String? string(String namespace, String key) => _strings[(namespace, key)];

  /// The values in [partition]; null when a page of it is not one the board's own code would read.
  static NvsValues? read(Uint8List partition) {
    final names = <int, String>{};
    final found = <({int ns, String key, String? text})>[];
    for (var at = 0; at + _page <= partition.length; at += _page) {
      if (!_readPage(Uint8List.sublistView(partition, at, at + _page), names, found)) return null;
    }
    final keys = <(String, String)>{};
    final strings = <(String, String), String>{};
    for (final (:ns, :key, :text) in found) {
      final name = names[ns];
      if (name == null) return null;
      keys.add((name, key));
      if (text != null) strings[(name, key)] = text;
    }
    return NvsValues._(keys, strings);
  }
}

bool _blank(Uint8List bytes) => bytes.every((b) => b == 0xff);

/// Adds what [page] holds; false when it cannot be read.
bool _readPage(Uint8List page, Map<int, String> names, List<({int ns, String key, String? text})> found) {
  final head = ByteData.sublistView(page, 0, _bitmap);
  final state = head.getUint32(0, Endian.little);
  if (state == _erased) return _blank(page);
  if (state != _active && state != _full && state != _freeing) return false;
  if (head.getUint32(28, Endian.little) != nvsCrc32(page.sublist(4, 28))) return false;
  for (var i = 0; i < _entries; i++) {
    if (page[_bitmap + i ~/ 4] >> (i % 4 * 2) & 3 != _written) continue;
    final at = _firstEntry + _entry * i;
    final e = Uint8List.sublistView(page, at, at + _entry);
    final span = e[2];
    if (span == 0 || i + span > _entries) return false;
    final d = ByteData.sublistView(e);
    if (d.getUint32(4, Endian.little) != nvsCrc32([...e.sublist(0, 4), ...e.sublist(8)])) return false;
    final key = latin1.decode(e.sublist(8, 24).takeWhile((b) => b != 0).toList());
    if (e[0] == 0) {
      // a namespace: its name and the number its values carry
      if (e[1] != _typeU8) return false;
      names[e[24]] = key;
    } else {
      found.add((ns: e[0], key: key, text: e[1] == _typeString ? _string(page, at, d.getUint16(24, Endian.little)) : null));
    }
    i += span - 1;
  }
  return true;
}

String _string(Uint8List page, int at, int length) {
  final from = at + _entry;
  return utf8.decode(page.sublist(from, (from + length).clamp(from, _page)).takeWhile((b) => b != 0).toList(), allowMalformed: true);
}
