// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5124 -- the board's answer to the app's challenge, read where it is read (a proof frame's JSON). Unchecked here: the
// check is verifyBoardProof. A payload that is not JSON, or misses a field, is no answer.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader, JsonShapeException;

import '../../trace/trace_logger.dart';
import '../board_proof.dart';

/// The answer in a proof frame's [payload], or null when it is not one.
BoardProofAnswer? boardProofAnswerOf(List<int> payload) {
  try {
    final decoded = jsonDecode(utf8.decode(payload));
    if (decoded is! Map) return null;
    final r = JsonReader.of(decoded, context: 'usb_link.proof');
    final (c, id, host, mac) = (r.stringOrNull('c'), r.stringOrNull('id'), r.stringOrNull('host'), r.stringOrNull('mac'));
    if (c == null || id == null || host == null || mac == null) return null;
    return BoardProofAnswer(challenge: c, id: id, host: host, mac: mac);
  } on FormatException catch (e, st) {
    // not JSON, or not text: no answer (the wait goes on until its limit)
    TraceLogger.instance.warn('devices', 'a board proof that is not JSON', error: e, stackTrace: st);
    return null;
  } on JsonShapeException catch (e, st) {
    // a field of another type: no answer
    TraceLogger.instance.warn('devices', 'a board proof of another shape', error: e, stackTrace: st);
    return null;
  }
}
