// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 -- what every personal host read (#2553: `my_reservations_page_v1`; #3634: `my_sessions_page_v1`) shares: where
// its next page starts, why it answered nothing usable, and the refusal that says so. Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import 'host_composition.dart';

/// Where the next page starts: the last row of the page before it.
@immutable
class HostCursor {
  const HostCursor({required this.afterStart, required this.afterId});

  factory HostCursor.fromJson(JsonReader r) => HostCursor(
        afterStart: r.dateTime('after_start').toUtc(),
        afterId: r.string('after_id'),
      );

  final DateTime afterStart;
  final String afterId;

  @override
  bool operator ==(Object other) =>
      other is HostCursor &&
      other.afterStart == afterStart &&
      other.afterId == afterId;

  @override
  int get hashCode => Object.hash(afterStart, afterId);
}

/// Why a read answered nothing usable. Each one is shown in its own words;
/// none of them is a reason to read the window another way.
enum HostReadFailure {
  /// The host has no such read (`my_reservations_page_v1`, `my_sessions_page_v1`): an older installation.
  unsupported,

  /// The host refused the caller (anonymous, delegated, no right).
  forbidden,

  /// The host refused the question (window, direction, cursor).
  invalid,

  /// The host's registry lacks the personal settings the read needs.
  misconfigured,

  /// The answer did not have the shape this reader understands.
  malformed,

  /// The answer is of another schema version.
  incompatible,

  /// No workspace context: nobody signed in or no workspace selected.
  noContext,

  /// #2553 C2 -- the host of a source cannot be reached with its own
  /// verified client here: not connected on this device, quarantined, or
  /// it identified itself as another installation.
  hostUnavailable,

  /// #2553 C3 -- the host no longer lists the row for me where it was:
  /// moved, deleted, or not mine any more.
  gone,
}

/// A typed refusal of the read, carrying the server's detail when one came.
class HostReadRefused implements Exception, HostWithdrawal {
  const HostReadRefused(this.failure, {this.detail});

  final HostReadFailure failure;
  final String? detail;

  /// #2553 C4 -- it refused me, it cannot be reached with its own verified client (not connected here, quarantined,
  /// another installation), or nobody is signed in. Anything else -- a lost network, a timeout, an answer this app
  /// cannot read -- is an outage: what was read stays, marked stale.
  @override
  bool get withdraws => switch (failure) {
    HostReadFailure.forbidden || HostReadFailure.hostUnavailable || HostReadFailure.noContext => true,
    _ => false,
  };

  @override
  String toString() =>
      'HostReadRefused(${failure.name}${detail == null ? '' : ': $detail'})';
}
