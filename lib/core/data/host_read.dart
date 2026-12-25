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

/// One read: the half-open window `[from, to)`, an optional workspace
/// filter, the direction and the cursor to continue from. Equal queries
/// share one feed; a changed window, filter or direction is a new one.
@immutable
class HostQuery {
  const HostQuery({
    required this.from,
    required this.to,
    this.workspaceId,
    this.direction = HostDirection.ascending,
    this.after,
  });

  final DateTime from;
  final DateTime to;
  final String? workspaceId;
  final HostDirection direction;
  final HostCursor? after;

  /// The same read, continued after [cursor].
  HostQuery continuedAfter(HostCursor cursor) =>
      HostQuery(
        from: from,
        to: to,
        workspaceId: workspaceId,
        direction: direction,
        after: cursor,
      );

  /// The parameters of `my_reservations_page_v1`, instants in UTC.
  Map<String, Object?> toRpcParams() => {
        'p_from': from.toUtc().toIso8601String(),
        'p_to': to.toUtc().toIso8601String(),
        'p_workspace_id': workspaceId,
        'p_direction': direction.wire,
        'p_after_start': after?.afterStart.toUtc().toIso8601String(),
        'p_after_id': after?.afterId,
      };

  @override
  bool operator ==(Object other) =>
      other is HostQuery &&
      other.from == from &&
      other.to == to &&
      other.workspaceId == workspaceId &&
      other.direction == direction &&
      other.after == after;

  @override
  int get hashCode => Object.hash(from, to, workspaceId, direction, after);
}

/// What the personal home lets a read be, as its platform registry says:
/// the default span a person starts with and the longest one asked
/// (`personal.reservation_window_days`, `personal.reservation_max_window_days`),
/// how many hosts are read at once (`personal.read_concurrency`) and how
/// long one host is waited for (`personal.read_timeout_seconds`).
@immutable
class PersonalReadLimits {
  const PersonalReadLimits({
    required this.windowDays,
    required this.maxDays,
    required this.concurrency,
    required this.timeout,
  });

  final int windowDays;
  final int maxDays;
  final int concurrency;
  final Duration timeout;
}

/// #2553 C2 -- one workspace host my account names: the installation, the
/// workspaces of mine it holds (by local id) and their names where known.
/// A source is read with its own verified client, never another's.
@immutable
class PersonalSource implements HostSource {
  const PersonalSource({
    required this.installationId,
    required this.workspaceIds,
    this.hostedHere = false,
    this.labels = const [],
  });

  @override
  final String installationId;
  @override
  final List<String> workspaceIds;

  /// The host is the installation my personal home is (combined).
  final bool hostedHere;

  /// The names of its workspaces I may read; empty when none is known.
  final List<String> labels;

  /// What a person calls this host: their businesses on it, each name once, or the one [workspaceId] where only that is
  /// looked at. Null when no name is known.
  String? named([String? workspaceId]) {
    final at = workspaceId == null ? -1 : workspaceIds.indexOf(workspaceId);
    if (at >= 0 && labels.length == workspaceIds.length) return labels[at];
    return labels.isEmpty ? null : labels.toSet().join(', ');
  }

  @override
  bool operator ==(Object other) =>
      other is PersonalSource &&
      other.installationId == installationId &&
      other.hostedHere == hostedHere &&
      _sameList(other.workspaceIds, workspaceIds) &&
      _sameList(other.labels, labels);

  @override
  int get hashCode => Object.hash(
        installationId,
        hostedHere,
        Object.hashAll(workspaceIds),
        Object.hashAll(labels),
      );
}

bool _sameList(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
