// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question about the old records in the Demo and in tests: a server that keeps the answers in memory and deletes nothing.
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:meta/meta.dart';

import '../core/links/demo_moved_business.dart';
import '../features/mcp/providers/old_records_providers.dart';
import '../features/workspace/domain/business_old_records.dart';

/// Answers as the old server does. It begins with a business that has not moved, as the one of the Demo.
@visibleForTesting
class FakeOldRecordsRepository implements OldRecordsRepository {
  FakeOldRecordsRepository({this.current = const OldRecords(state: OldRecordsState.none), this.serverName = 'old-server.example.com', DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  @override
  final String serverName;

  /// How far the question is.
  OldRecords current;

  /// What the next call is refused with; null when it is answered.
  Exception? refused;

  /// The answers the owner gave, a yes with the name they typed.
  final List<String> answers = [];

  /// A business that moved to the made-up new server and whose owner is asked today, with two lines only the old server knows.
  static OldRecords asked(DateTime now, {OldRecordsState state = OldRecordsState.asks, bool fileReady = false}) => OldRecords(
    state: state,
    name: 'Atelier Nord',
    address: demoNewServerAddress,
    movedAt: now.subtract(demoMovedAgo),
    asksAt: now,
    goesAt: state == OldRecordsState.agreed ? now.add(demoGoesAfter) : null,
    copiedAt: now.subtract(demoMovedAgo),
    rows: 4812,
    files: 37,
    people: 3,
    fileLines: 2,
    fileReady: fileReady,
  );

  /// Gives [answer], or refuses.
  Future<T> _say<T>(T Function() answer) async => refused == null ? answer() : throw refused!;

  @override
  Future<OldRecords> read(String workspaceId) => _say(() => current);

  @override
  Future<OldRecordsFile> file(String workspaceId) => _say(
    () => OldRecordsFile.fromJson(const {
      'format': 1,
      'business': 'demo-business',
      'name': 'Demo',
      'made_at': '2026-12-29T09:00:00Z',
      'reads': [
        {'record': 'data_access_log', 'at': '2026-12-02T09:00:00Z'},
      ],
      'late_payments': [
        {'provider': 'stripe', 'number': 'demo-late', 'kind': 'refund', 'day': '2026-12-03', 'by_itself': false},
      ],
    }),
  );

  @override
  Future<void> fileDone(String workspaceId, int? lines) => _say(() => current = _as(current.state, ready: true));

  @override
  Future<OldRecords> answer(String workspaceId, {required bool yes, String name = ''}) => _say(() {
    answers.add(yes ? 'yes: $name' : 'no');
    return current = yes
        ? _as(OldRecordsState.agreed, ready: true, goesAt: _now().add(demoGoesAfter))
        : _as(OldRecordsState.waits, ready: false, asksAt: _now().add(demoMovedAgo));
  });

  /// The same business in [state].
  OldRecords _as(OldRecordsState state, {required bool ready, DateTime? asksAt, DateTime? goesAt}) => OldRecords(
    state: state,
    name: current.name,
    address: current.address,
    movedAt: current.movedAt,
    asksAt: asksAt ?? current.asksAt,
    goesAt: goesAt,
    copiedAt: current.copiedAt,
    rows: current.rows,
    files: current.files,
    people: current.people,
    fileLines: current.fileLines,
    fileReady: ready,
  );
}

/// The question about the old records in the Demo.
List<Override> demoOldRecordsOverrides(DateTime Function() now) =>
    [oldRecordsRepositoryProvider.overrideWithValue(FakeOldRecordsRepository(now: now))];
