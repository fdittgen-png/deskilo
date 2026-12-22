// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a failed write leaves open: refused, so nothing was written, or without an answer, so it may be saved.
import '../backend/connection_outcome.dart';
import 'app_failure_from.dart';
import '../failure/app_failure.dart';

/// Whether a write that failed with [error] may be saved all the same: the server's answer was lost, or it came and
/// could not be read. A refusal the server worded is never one of them.
bool writeMayBeSaved(Object error) =>
    leftOutcomeUnknown(error) ||
    switch (appFailureFrom(error)) {
      TransportFailure() || Unreadable() => true,
      Refusal() || Defect() => false,
    };
