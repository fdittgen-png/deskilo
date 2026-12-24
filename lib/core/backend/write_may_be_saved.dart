// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a failed write leaves open: refused, so nothing was written, or without an answer, so it may be saved.
import '../data/app_failure_from.dart';
import '../failure/app_failure.dart';
import 'connection_outcome.dart';

/// Whether a write that failed with [error] may be saved all the same: the server's answer was lost, or it came and
/// could not be read. A refusal the server worded is never one of them, nor a server that stopped and undid everything:
/// only when the same request was sent [earlier] and left without an answer, since the first may stand.
bool writeMayBeSaved(Object error, {bool earlier = false}) =>
    leftOutcomeUnknown(error) ||
    staysUnknown(error, earlier: earlier) ||
    switch (appFailureFrom(error)) {
      TransportFailure(nothingDone: true) => false,
      TransportFailure() || Unreadable() => true,
      Refusal() || Defect() => false,
    };
