// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4906 -- what a board says of itself in the hello frame of its USB link, read where it is read. Unauthenticated: shown
// to a person, never trusted for a decision. A hello that is not JSON, or names no board, is no hello.
import 'dart:convert';

import 'package:meta/meta.dart' show immutable;

import '../../trace/trace_logger.dart';

@immutable
class UsbLinkBoardHello {
  const UsbLinkBoardHello({required this.id, this.firmware});

  /// The board's id as it says it (its readable short id).
  final String id;

  /// The firmware it says it runs, when it says one.
  final String? firmware;

  /// The hello in [payload], or null when it is not one.
  static UsbLinkBoardHello? fromPayload(List<int> payload) {
    try {
      final json = jsonDecode(utf8.decode(payload));
      if (json is! Map) return null;
      final id = json['id'];
      if (id is! String || id.isEmpty) return null;
      final firmware = json['fw'];
      return UsbLinkBoardHello(
        id: id,
        firmware: firmware is String ? firmware : null,
      );
    } on FormatException catch (e, st) {
      // not JSON: a board that names nobody (the streams still work)
      TraceLogger.instance.warn(
        'devices',
        'a board hello that is not JSON',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }
}
