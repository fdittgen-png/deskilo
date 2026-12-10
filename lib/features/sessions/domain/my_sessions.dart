// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 PR 2 -- the person's sessions as a host answers them (`my_sessions_page_v1`, 1143): each booking of a session,
// in its own state, read from every host the account names the way the place bookings are (core/data/host_composition).
// The host decides whether its check-in is open and until when it may be cancelled; the app never computes either.
// A state this build does not know stays a readable row with no action offered (K3, #3730): it is never left out and
// never read as a confirmed one. A waiting place is its own state, never a commitment. Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../../../core/data/host_composition.dart';
import '../../../core/data/host_read.dart';
import '../../reservations/domain/my_reservations.dart' show MyReservationsSource;

const int _schemaVersion = 1;

/// Where a booking of a session stands, as its host says; [unknown] for a state of a later host.
enum MySessionState {
  booked('booked'),
  waiting('waiting'),
  offered('offered'),
  held('held'),
  cancelled('cancelled'),
  attended('attended'),
  noShow('no_show'),
  unknown('');

  const MySessionState(this.wire);
  final String wire;

  static MySessionState of(String wire) =>
      values.firstWhere((s) => s != unknown && s.wire == wire, orElse: () => unknown);

  /// A place the person holds in the session: it is theirs to turn up to.
  bool get confirmed => this == booked || this == held || this == attended;

  /// A place the person waits for or is offered: its own row, never a commitment.
  bool get waits => this == waiting || this == offered;
}

/// One booking of a session of the person's, in one business.
@immutable
class MySessionItem implements HostRow {
  const MySessionItem({
    required this.id,
    required this.workspaceId,
    required this.workspaceName,
    required this.sessionId,
    required this.serviceId,
    required this.serviceName,
    required this.practitionerName,
    required this.roomName,
    required this.startsAt,
    required this.endsAt,
    required this.state,
    required this.stateWire,
    required this.canCheckIn,
    this.waitingPosition,
    this.offeredUntil,
    this.cancelDeadline,
  });

  factory MySessionItem.fromJson(Object? raw, {required String context}) {
    final r = JsonReader.of(raw, context: context);
    final wire = r.string('state');
    final state = MySessionState.of(wire);
    return MySessionItem(
      id: r.string('id'),
      workspaceId: r.string('workspace_id'),
      workspaceName: r.string('workspace_name'),
      sessionId: r.string('session_id'),
      serviceId: r.string('service_id'),
      serviceName: r.string('service_name'),
      practitionerName: r.string('practitioner_name'),
      roomName: r.string('room_name'),
      startsAt: r.dateTime('starts_at').toUtc(),
      endsAt: r.dateTime('ends_at').toUtc(),
      state: state,
      stateWire: wire,
      // A state this build does not know offers nothing, whatever the host says.
      canCheckIn: state != MySessionState.unknown && r.isTrue('can_check_in'),
      waitingPosition: r.intOrNull('waiting_position'),
      offeredUntil: r.dateTimeOrNull('offered_until')?.toUtc(),
      cancelDeadline: r.dateTimeOrNull('cancel_deadline')?.toUtc(),
    );
  }

  /// The booking's id.
  @override
  final String id;
  @override
  final String workspaceId;
  final String workspaceName;
  final String sessionId;

  /// The service's opaque reference (#3643.A): never matched by its name.
  final String serviceId;
  final String serviceName;

  /// Who gives the session and where; empty when the host names none.
  final String practitionerName;
  final String roomName;
  @override
  final DateTime startsAt;
  final DateTime endsAt;
  final MySessionState state;

  /// The state as the host wrote it, kept for a state this build does not know.
  final String stateWire;

  /// The host opens the check-in now.
  final bool canCheckIn;

  /// The place in the waiting list, for a waiting booking.
  final int? waitingPosition;

  /// Until when an offered place may be taken.
  final DateTime? offeredUntil;

  /// Until when the booking may be cancelled without losing what paid it.
  final DateTime? cancelDeadline;
}

/// One page of `my_sessions_page_v1`.
@immutable
class MySessionsPage implements HostPage<MySessionItem, HostCursor> {
  const MySessionsPage({required this.items, required this.next, required this.hasMore, this.zones = const {}});

  /// The strict read of the wire page: its version, its shape and every row, an unknown state kept readable.
  factory MySessionsPage.decode(Object? raw) {
    const context = 'my_sessions_page_v1';
    final r = JsonReader.of(raw, context: context);
    final version = r.integer('schema_version');
    if (version != _schemaVersion) {
      throw HostReadRefused(HostReadFailure.incompatible, detail: 'schema_version $version');
    }
    final hasMore = r.raw('has_more');
    if (hasMore is! bool) {
      throw JsonShapeException(context, 'has_more', 'bool', '${hasMore.runtimeType}');
    }
    final next = r.objectOrNull('next');
    if (hasMore && next == null) {
      throw const JsonShapeException(context, 'next', 'a cursor when has_more', 'null');
    }
    return MySessionsPage(
      items: List.unmodifiable([
        for (final item in r.requiredList('items')) MySessionItem.fromJson(item, context: '$context.items'),
      ]),
      next: next == null ? null : HostCursor.fromJson(next),
      hasMore: hasMore,
    );
  }

  @override
  final List<MySessionItem> items;
  @override
  final HostCursor? next;
  @override
  final bool hasMore;

  /// The IANA zone of each business the items name, as the host's own business row holds it.
  @override
  final Map<String, String> zones;

  /// This page with the [zones] its host named.
  MySessionsPage withZones(Map<String, String> zones) =>
      MySessionsPage(items: items, next: next, hasMore: hasMore, zones: Map.unmodifiable(zones));
}

/// Where the person's sessions are read from: one page of one host at a time (a host as the account names it, the
/// same sources My reservations reads).
abstract interface class MySessionsRepository {
  /// One page of [source]'s sessions of the person's for [query], with the zones of its businesses; a typed
  /// [HostReadRefused] when the host refuses, is unavailable or answers what this app cannot read.
  Future<MySessionsPage> page(MyReservationsSource source, HostQuery query);
}
