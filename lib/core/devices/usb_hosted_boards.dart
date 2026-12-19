// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5125 -- the boards this computer hosts on its cables, by the id each says in its hello, with the port it was last
// on: kept on this device, so an app started again looks for them and relays them without a Connect. A board leaves the
// list when the person stops it; one that never comes back stays, and is looked for again at the next start.
import 'dart:convert';

import '../storage/prefs_stores.dart';
import '../trace/trace_logger.dart';

/// Where the hosted boards are kept: hello id -> the port it was last on.
abstract interface class HostedBoardsStore {
  Future<Map<String, String>> read();

  Future<void> write(Map<String, String> boards);
}

/// The hosted boards in the device's storage.
class SharedHostedBoardsStore implements HostedBoardsStore {
  const SharedHostedBoardsStore();

  static const _store = PrefsStringStore('usb_hosted_boards');

  @override
  Future<Map<String, String>> read() async {
    final raw = await _store.read();
    if (raw == null) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      return {
        for (final MapEntry(:key, :value) in decoded.entries)
          if (key is String && value is String) key: value,
      };
    } on FormatException catch (e, st) {
      // a list that cannot be read hosts nothing: the person connects the boards again
      TraceLogger.instance.warn('devices', 'the hosted boards kept cannot be read', error: e, stackTrace: st);
      return const {};
    }
  }

  @override
  Future<void> write(Map<String, String> boards) => _store.write(boards.isEmpty ? null : jsonEncode(boards));
}
