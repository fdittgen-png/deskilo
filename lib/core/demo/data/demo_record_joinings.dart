// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Joining two records in the Demo, by the rules of the server for what the Demo's records can hold.
import '../../parties/record_joining.dart';

/// One record as the Demo compares it: its [number], its [fields] by the server's names, what would move by kind, how many
/// invoices and past classes stay with it, and what speaks against a joining.
typedef DemoJoinRecord = ({
  String number,
  Map<String, String> fields,
  Map<String, int> moves,
  int invoices,
  int pastClasses,
  bool hasLogin,
  bool isMember,
  bool worksHere,
});

/// The joinings of the Demo, kept in memory. [recordOf] reads a record as it is now, null for none.
class DemoRecordJoinings implements RecordJoinings {
  DemoRecordJoinings({required this.recordOf, this.me = 'member-1', this.guard, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final DemoJoinRecord? Function(String workspaceId, String id) recordOf;

  /// The member who joins; nobody joins a record of their own.
  final String me;
  final DateTime Function() _now;

  /// Refuses whoever lacks a right or the function for joining records in the business; null lets everybody through.
  final void Function(String workspaceId)? guard;

  final Map<String, List<RecordJoining>> _open = {};
  final Map<String, RecordJoined> _answers = {};
  final Set<String> _separations = {};

  /// The rows used since they moved, by joining: a test or the Demo puts a table's name here.
  final Map<String, List<String>> usedSince = {};

  /// The joinings that were asked for, each with the revision and request id it was sent with.
  final List<({String stays, String goes, String revision, String requestId})> asked = [];

  @override
  Future<RecordJoinPreview> preview(String workspaceId, {required String one, required String other}) async {
    guard?.call(workspaceId);
    final (a, b) = (_record(workspaceId, one), _record(workspaceId, other));
    return RecordJoinPreview(
      one: one,
      other: other,
      numbers: {one: a.number, other: b.number},
      differs: {
        for (final key in {...a.fields.keys, ...b.fields.keys})
          if ((one: a.fields[key] ?? '', other: b.fields[key] ?? '') case final pair when pair.one != pair.other)
            key: pair,
      },
      notShown: const [],
      oneStays: _way(workspaceId, stays: one, goes: other),
      otherStays: _way(workspaceId, stays: other, goes: one),
    );
  }

  @override
  Future<RecordJoined> join(
    String workspaceId, {
    required String stays,
    required String goes,
    required String revision,
    required String requestId,
  }) async {
    guard?.call(workspaceId);
    asked.add((stays: stays, goes: goes, revision: revision, requestId: requestId));
    // the same request asked twice is answered once
    if (_answers[requestId] case final done?) return done;
    final way = _way(workspaceId, stays: stays, goes: goes);
    if (way.refused.isNotEmpty) throw recordJoinRefused(way.refused);
    if (way.revision != revision) throw recordJoinStale();
    final id = 'joining-$requestId';
    final number = _record(workspaceId, goes).number;
    (_open[workspaceId] ??= []).insert(0, (id: id, stays: stays, goes: goes, number: number, by: me, at: _now()));
    return _answers[requestId] = RecordJoined(id: id, stays: stays, goes: goes, effect: way.effect);
  }

  @override
  Future<void> separate(String workspaceId, {required String joiningId, required String requestId}) async {
    guard?.call(workspaceId);
    if (_separations.contains(requestId)) return;
    final held = _open[workspaceId]?.where((j) => j.id == joiningId).firstOrNull;
    if (held == null) throw recordJoinUsed(const ['separated']);
    if (held.stays == me || held.goes == me) throw recordJoinRefused(const ['own_record']);
    if (usedSince[joiningId] case final used? when used.isNotEmpty) throw recordJoinUsed(used);
    _open[workspaceId]!.remove(held);
    _separations.add(requestId);
  }

  @override
  Future<List<RecordJoining>> open(String workspaceId) async => List.of(_open[workspaceId] ?? const []);

  @override
  Future<Map<String, String>> joinedInto(String workspaceId) async => {
    for (final j in _open[workspaceId] ?? const <RecordJoining>[]) j.goes: j.stays,
  };

  /// The record [id], or the server's answer to one it does not know.
  DemoJoinRecord _record(String workspaceId, String id) =>
      recordOf(workspaceId, id) ?? (throw StateError('unknown record'));

  /// What joining [goes] into [stays] would do and every reason against it, sorted as the server sorts them.
  RecordJoinWay _way(String workspaceId, {required String stays, required String goes}) {
    final (s, g) = (_record(workspaceId, stays), _record(workspaceId, goes));
    final joined = {for (final j in _open[workspaceId] ?? const <RecordJoining>[]) j.goes};
    bool differ(String key) {
      String plain(DemoJoinRecord r) => (r.fields[key] ?? '').toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
      return plain(s).isNotEmpty && plain(g).isNotEmpty && plain(s) != plain(g);
    }

    final refused = stays == goes
        ? ['same_record']
        : ([
            if (joined.contains(stays) || joined.contains(goes)) 'joined',
            if (s.hasLogin && g.hasLogin) 'both_login' else if (g.hasLogin) 'login_goes',
            if (g.isMember) 'member_goes',
            if (stays == me || goes == me) 'own_record',
            for (final key in const ['vat_id', 'legal_id'])
              if (differ(key)) key,
            if ((s.fields['company'] ?? '').isEmpty != (g.fields['company'] ?? '').isEmpty) 'person_and_company',
            if (s.worksHere || g.worksHere) 'works_here',
          ]..sort());
    return RecordJoinWay(
      refused: refused,
      effect: RecordJoinEffect(moves: g.moves, invoices: g.invoices, pastClasses: g.pastClasses),
      open: null,
      revision: '$stays|$goes|${s.fields}|${g.fields}|${g.moves}',
    );
  }
}
