// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What waits for a person in each of the businesses they belong to: how many things and since when, never what they
// are. Deciding stays in the business; Me says where to go. Pure: no provider, no context.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import '../../../core/text/collation.dart';
import '../../workspace/domain/workspace.dart';
import 'space_pairs.dart';

/// What of the businesses on other servers waits: a connection to agree to, a connection to look at because a message did not
/// arrive or the business moved, or an order to answer or to look at. The names are the server's.
enum OtherServersPart { agree, messages, orders }

/// The side a business has towards one on another server: it buys there, or it sells there.
enum OtherServersSide { buyer, seller }

/// One part of what waits of businesses on other servers, which the person may act on.
@immutable
class OtherServersWaiting {
  const OtherServersWaiting({required this.part, required this.count, this.since, this.side, this.record});

  /// The part [part] as the server counts it in [r].
  factory OtherServersWaiting.fromJson(OtherServersPart part, JsonReader r) => OtherServersWaiting(
    part: part,
    count: r.integer('count'),
    since: r.dateTimeOrNull('since'),
    side: OtherServersSide.values.asNameMap()[r.stringOrNull('side')],
    record: r.stringOrNull('record'),
  );

  final OtherServersPart part;
  final int count;

  /// When the oldest of them began to wait; null when the server gave no time.
  final DateTime? since;

  /// The side all of them are on; null when they are on both.
  final OtherServersSide? side;

  /// The one supplier or customer, or the one order, all of them are about; null when there are several.
  final String? record;
}

/// What waits for the person in one business, on one side of it.
@immutable
class BusinessWaiting {
  const BusinessWaiting({
    required this.workspaceId,
    this.count = 0,
    this.since,
    this.partial = false,
    this.otherServers = const [],
    this._restSince,
  });

  /// One row of `my_waiting_v1`: its lists added up, the oldest of their times kept. A list the person may not open is
  /// not in the row. What waits of other servers is also told by its parts; a server from before them gives the sum alone.
  factory BusinessWaiting.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'my_waiting_v1');
    var count = 0;
    DateTime? since, restSince;
    DateTime? older(DateTime? a, DateTime? b) => a == null || b != null && b.isBefore(a) ? b : a;
    final servers = r.objectOrNull('other_servers');
    final parts = [
      for (final part in OtherServersPart.values)
        if (servers?.objectOrNull(part.name) case final said?) OtherServersWaiting.fromJson(part, said),
    ];
    for (final kind in const ['requests', 'joins', 'links', 'invoices', 'orders', 'other_servers']) {
      final list = r.objectOrNull(kind);
      if (list == null) continue;
      count += list.integer('count');
      final at = list.dateTimeOrNull('since');
      since = older(since, at);
      if (kind != 'other_servers') restSince = older(restSince, at);
    }
    return BusinessWaiting(
      workspaceId: r.string('workspace_id'),
      count: count,
      since: since,
      partial: r.strings('failed').isNotEmpty,
      otherServers: [for (final p in parts) if (p.count > 0) p],
      restSince: restSince,
    );
  }

  final String workspaceId;

  /// Everything that waits in this business for the person.
  final int count;

  /// When the oldest of them began to wait; null when nothing waits.
  final DateTime? since;

  /// True when a list of this business could not be read: [count] is then what is known, not everything.
  final bool partial;

  /// What of [count] is about businesses on other servers, part by part; empty where nothing is, or an older server does not say.
  final List<OtherServersWaiting> otherServers;
  final DateTime? _restSince;

  /// What waits beside [otherServers].
  int get rest => otherServers.fold(count, (left, part) => left - part.count);

  /// When the oldest of [rest] began to wait.
  DateTime? get restSince => otherServers.isEmpty ? since : _restSince;
}

/// Where a person's waiting things are read, across their businesses. The Demo and the tests answer it from memory.
abstract interface class MyWaitingPort {
  /// One entry per business and side the person is active in; empty where the server cannot say it yet.
  Future<List<BusinessWaiting>> read();
}

/// A business in which something waits, with what waits there.
typedef WaitingBusiness = ({Workspace business, BusinessWaiting waiting});

/// What Me lists of [waiting] for a person who belongs to [workspaces]: the businesses in which something waits, and
/// those that could not be read in full. Real sides come first and test sides last, each with what waits longest on
/// top. A person with one business (both its sides are one) gets neither: their business says it itself.
({List<WaitingBusiness> rows, List<Workspace> unread}) waitingBusinesses(
  List<BusinessWaiting> waiting,
  List<Workspace> workspaces,
) {
  if (pairSides(workspaces).length < 2) return (rows: const [], unread: const []);
  final byId = {for (final w in workspaces) w.id: w};
  final known = [
    for (final w in waiting)
      if (byId[w.workspaceId] case final business?) (business: business, waiting: w),
  ];
  int side(WaitingBusiness b) => b.business.env.isProduction ? 0 : 1;
  final rows = [for (final b in known) if (b.waiting.count > 0) b]
    ..sort((a, b) {
      final bySide = side(a) - side(b);
      if (bySide != 0) return bySide;
      final (from, to) = (a.waiting.since, b.waiting.since);
      final byAge = from == null || to == null ? 0 : from.compareTo(to);
      return byAge != 0 ? byAge : compareNames(a.business.name, b.business.name);
    });
  return (rows: rows, unread: [for (final b in known) if (b.waiting.partial) b.business]);
}
