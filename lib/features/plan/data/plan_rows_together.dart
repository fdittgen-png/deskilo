// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../../../core/data/server_names.dart';

/// The rows of one floor's plan, a list for each of 'offices', 'desks', 'seats' and 'images'.
typedef PlanRows = Map<String, List<Map<String, dynamic>>>;

/// Reads the plans of the floors that are asked for at the same moment in one go.
///
/// A page that shows a whole business asks for each floor by itself. Six floors were 24 requests that started together and
/// waited for each other on the server; together they are four, whatever the number of floors.
class PlanRowsTogether {
  /// Reads over [_client].
  PlanRowsTogether(this._client);

  final SupabaseClient _client;

  /// The most floors one request names, so that its address stays short.
  static const _most = 40;

  /// The floors asked for since the last read went out, each with the answer its callers wait for.
  Map<String, Completer<PlanRows>> _asked = {};

  /// The rows of the floor [levelId]. The read goes out at the end of the current turn, with every other floor asked for until
  /// then; a floor asked for twice in that time is read once.
  Future<PlanRows> of(String levelId) {
    if (_asked.isEmpty) Timer.run(_send);
    return _asked.putIfAbsent(levelId, Completer.new).future;
  }

  /// Reads the floors that were asked for and gives each its own rows, or the error of the read to all of them.
  Future<void> _send() async {
    final asked = _asked;
    _asked = {};
    final ids = asked.keys.toList();
    for (var from = 0; from < ids.length; from += _most) {
      final some = ids.skip(from).take(_most).toList();
      try {
        final rows = await _read(some);
        for (final id in some) {
          asked[id]!.complete(rows[id]);
        }
      } catch (error, stack) {
        for (final id in some) {
          asked[id]!.completeError(error, stack);
        }
      }
    }
  }

  /// The rooms, desks, seats and pictures of the floors [ids], all four read at the same time.
  ///
  /// Each table filters by the floor itself, so no read waits for the answer of an earlier one, and counts its first page, so a
  /// table that fits in one page is one round trip. If one of the four fails, no floor gets a part of its plan.
  Future<Map<String, PlanRows>> _read(List<String> ids) async {
    // Future.wait, not a record's `.wait`: a failure keeps its own type, which the cache reads to tell a refusal from a
    // missing connection, and a second failure among the reads in flight stays handled.
    final [offices, desks, seats, images] = await Future.wait([
      _rows(ServerTable.offices, '*', 'level_id', ids),
      // A desk carries no floor: its room, embedded for the filter only, says it. A seat reaches it through its desk.
      _rows(ServerTable.desks, '*, ${ServerTable.offices}!inner(level_id)', '${ServerTable.offices}.level_id', ids),
      _rows(
        ServerTable.seats,
        '*, ${ServerTable.desks}!inner(${ServerTable.offices}!inner(level_id))',
        '${ServerTable.desks}.${ServerTable.offices}.level_id',
        ids,
      ),
      _rows(ServerTable.planImages, '*', 'level_id', ids),
    ]);
    final plans = <String, PlanRows>{
      for (final id in ids) id: {'offices': [], 'desks': [], 'seats': [], 'images': []},
    };
    for (final row in offices) {
      plans[row['level_id']]?['offices']?.add(row);
    }
    // What was embedded goes again: the copy that is kept holds the columns of the table, as a plain read gives them.
    for (final row in desks) {
      plans[_floorOf(row.remove(ServerTable.offices))]?['desks']?.add(row);
    }
    for (final row in seats) {
      final desk = row.remove(ServerTable.desks);
      plans[_floorOf(desk is Map ? desk[ServerTable.offices] : null)]?['seats']?.add(row);
    }
    for (final row in images) {
      plans[row['level_id']]?['images']?.add(row);
    }
    return plans;
  }

  /// The floor an embedded [room] stands on.
  Object? _floorOf(Object? room) => room is Map ? room['level_id'] : null;

  /// Every row of [table] whose [floor] column names one of [ids], also past the server's limit for one answer.
  Future<List<Map<String, dynamic>>> _rows(String table, String columns, String floor, List<String> ids) => fetchAllPages(
    table: table,
    build: () {
      final all = _client.from(table).select(columns);
      return (ids.length == 1 ? all.eq(floor, ids.single) : all.inFilter(floor, ids)).order('id', ascending: true);
    },
  );
}
