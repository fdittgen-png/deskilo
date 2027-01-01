// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5851 -- whether a request can count on an answer. A device that wakes up asks before its connection is back; a list read
// again at that moment would be replaced by a failure although its rows are at hand. Whoever can wait, waits for the first
// answer to any request.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What this process knows of its connection; every client it has tells it.
final serverReach = ServerReach();

/// [serverReach], for whoever waits for it.
final serverReachProvider = Provider<ServerReach>((ref) => serverReach, name: 'serverReachProvider');

/// Remembers whether the last request was answered.
class ServerReach {
  Completer<void>? _answer;

  /// Ends at once while the last request was answered, else with the next answer.
  Future<void> get reached => _answer?.future ?? Future.value();

  /// A server answered, whatever it said.
  void answered() {
    _answer?.complete();
    _answer = null;
  }

  /// A request got no answer, or the device was away: nobody knows whether the next one gets one.
  void unsure() => _answer ??= Completer<void>();
}
