// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../domain/take_on_file.dart';

/// The request id under which [file] is handed over: the same file has the same id on every device and after the app
/// was closed, so a file whose answer was lost is not handed over twice.
///
/// The server keeps the whole request beside the id and refuses another one under it. The name and the lines are
/// therefore part of the id beside the kind and the fingerprint: a file that was renamed, or whose 1.234 another
/// person's format reads as another number, is another request about the same file.
String takeOnRequestId(TakeOnFile file) {
  final content = jsonEncode([
    file.kind.wire,
    file.sha256,
    file.name,
    [for (final line in file.lines) line.toRow()],
  ]);
  final bytes = sha256.convert(utf8.encode(content)).bytes.sublist(0, 16);
  bytes[6] = (bytes[6] & 0x0f) | 0x80; // version 8: a hash of one's own making
  bytes[8] = (bytes[8] & 0x3f) | 0x80; // variant 1
  final hex = [for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0')].join();
  return [
    hex.substring(0, 8), hex.substring(8, 12), hex.substring(12, 16), hex.substring(16, 20), hex.substring(20), //
  ].join('-');
}
