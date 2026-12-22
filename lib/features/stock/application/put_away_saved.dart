// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a failed put-away leaves open: refused, so nothing was written, or without an answer, so it may be saved.
import '../../../core/backend/connection_outcome.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';

/// Whether a put-away that failed with [error] may be saved all the same: the server's answer was lost, or it came and
/// could not be read. A refusal the server worded is never one of them.
bool putAwayMayBeSaved(Object error) =>
    leftOutcomeUnknown(error) ||
    switch (appFailureFrom(error)) {
      TransportFailure() || Unreadable() => true,
      Refusal() || Defect() => false,
    };
