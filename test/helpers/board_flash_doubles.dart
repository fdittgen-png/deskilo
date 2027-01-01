// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5257 -- a board's flash as its build lays it out, for the board tests: the partition tables of the repository's own
// CSV files as bytes, a layout of before the slots grew, programs that begin as one, the flash fields of install.json,
// and the part where a board keeps its identity and an unsettled payment (made-up values only).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;
import 'package:deskilo/core/devices/device_code.dart' show BoardProfile;
import 'package:deskilo/core/devices/esp_rom/partition_table.dart';

/// What install.json says of the flash of a board with 4 MB.
const flashFields = {'flash_size': '4MB', 'flash_mode': 'dio', 'idf_version': '5.5.6'};

/// The same for the ESP32-P4's 16 MB.
const p4FlashFields = {'flash_size': '16MB', 'flash_mode': 'dio', 'idf_version': '5.5.6'};

const _types = {'app': 0, 'data': 1};
const _subtypes = {'ota': 0x00, 'phy': 0x01, 'nvs': 0x02, 'ota_0': 0x10, 'ota_1': 0x11};

/// The parts a partition CSV of ESP-IDF names.
List<FlashPartition> partitionsInCsv(String csv) => [
  for (final line in const LineSplitter().convert(csv))
    if (line.split('#').first.split(',').map((f) => f.trim()).toList() case [final name, final type, final sub, final at, final size, ...])
      (name: name, type: _types[type]!, subtype: _subtypes[sub] ?? int.parse(sub), offset: int.parse(at), size: int.parse(size)),
];

/// The parts of [profile]'s flash, from the file its firmware is built with.
List<FlashPartition> partitionsOf(BoardProfile profile) => partitionsInCsv(
  File(profile == BoardProfile.crowpanelP4 ? 'firmware/till/partitions_p4.csv' : 'firmware/till/partitions.csv')
      .readAsStringSync(),
);

/// The ESP32 boards' layout before #5257: slots of 1536 KB, the board's own parts right after them.
final oldPartitions = partitionsInCsv('''
nvs,      data, nvs,     0x9000,   0x6000,
otadata,  data, ota,     0xf000,   0x2000,
phy_init, data, phy,     0x11000,  0x1000,
ota_0,    app,  ota_0,   0x20000,  0x180000,
ota_1,    app,  ota_1,   0x1a0000, 0x180000,
attempts, data, nvs,     0x320000, 0x6000,
journal,  data, 0x40,    0x326000, 0xBA000,
''');

/// [parts] as the table a build writes: an entry each, their MD5, and nothing after.
Uint8List partitionTableImage(List<FlashPartition> parts) {
  final out = Uint8List(partitionTableSize)..fillRange(0, partitionTableSize, 0xff);
  for (final (i, p) in parts.indexed) {
    out
      ..fillRange(i * 32, i * 32 + 32, 0)
      ..setRange(i * 32 + 12, i * 32 + 12 + p.name.length, latin1.encode(p.name));
    ByteData.sublistView(out, i * 32, i * 32 + 32)
      ..setUint16(0, 0xaa50)
      ..setUint8(2, p.type)
      ..setUint8(3, p.subtype)
      ..setUint32(4, p.offset, Endian.little)
      ..setUint32(8, p.size, Endian.little);
  }
  final end = parts.length * 32;
  return out
    ..[end] = 0xeb
    ..[end + 1] = 0xeb
    ..setRange(end + 16, end + 32, md5.convert(out.sublist(0, end)).bytes);
}

/// A program of [n] bytes: it begins as one, the rest from [seed].
Uint8List programImage(int n, int seed) =>
    Uint8List.fromList(List.generate(n, (i) => (i * 17 + seed) & 0xff))..[0] = 0xe9;

/// The id [boardAttempts] names itself by.
const attemptsBoardId = 'a2fa6c72-0000-4000-8000-00000000000a';

/// The `attempts` part as ESP-IDF's own nvs_partition_gen.py (v5.5.6) writes it: the board's secret and id and, with
/// [payment], a payment sent and not settled (made-up bytes). Without it the payment's entries are marked erased, as the
/// board marks them once it is settled.
Uint8List boardAttempts({required bool payment}) {
  const page =
    'feffffff00000000feffffffffffffffffffffffffffffffffffffff842dbab9aaaaaaffffffffffffffffffffffffffffffffffffffffff'
    'ffffffffffffffff000101ffc8d5fcba7061790000000000000000000000000001ffffffffffffff01420300ec132705617474656d707400'
    '00000000000000002200ffff18753af300112233445566778899aabbccddeeff00112233445566778899aabbccddeeff0011ffffffffffff'
    'ffffffffffffffffffffffffffffffffffffffffffffffff014801ffa2a522fd617474656d7074000000000000000000220000000100ffff'
    '000101ff0ac272f26465766963650000000000000000000002ffffffffffffff02420200edc4500d73656372657400000000000000000000'
    '2000ffffd8d4d377000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f024801fff902d6d97365637265740000'
    '0000000000000000200000000100ffff022103ffefe3b2cd696400000000000000000000000000002500ffff0d129bde6132666136633732'
    '2d303030302d343030302d383030302d30303030303030303030306100ffffffffffffffffffffffffffffffffffffffffffffffffffffff';
  final out = Uint8List(0x6000)..fillRange(0, 0x6000, 0xff);
  for (var i = 0; i < page.length ~/ 2; i++) {
    out[i] = int.parse(page.substring(i * 2, i * 2 + 2), radix: 16);
  }
  if (!payment) {
    // the blob's entry, its two entries of bytes and its index: entries 1 to 4
    out[32] = 0x02;
    out[33] = 0xa8;
  }
  return out;
}
