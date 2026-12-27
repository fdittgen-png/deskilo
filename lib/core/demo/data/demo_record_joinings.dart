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
});

/// One kind of rows that a joining moves in the Demo, by the server's [kind] and [table]. [ahead] names the rows of a record
/// that lie ahead, [move] writes one for another record, and [stands] says how a row is now, so that a separation sees
/// whether it was used since. [twin] says whether the record that stays has the same as a row already: that one stays where it is.
class DemoJoinPart {
  const DemoJoinPart({
    required this.kind,
    required this.table,
    required this.ahead,
    required this.move,
    required this.stands,
    this.twin,
  });

  final String kind;
  final String table;
  final List<String> Function(String workspaceId, String id) ahead;
  final void Function(String workspaceId, String row, String to) move;
  final String Function(String workspaceId, String row) stands;
  final bool Function(String workspaceId, String row, String stays)? twin;

  /// The rows of [goes] that move when it is joined into [stays].
  List<String> moving(String workspaceId, {required String stays, required String goes}) => [
    for (final row in ahead(workspaceId, goes))
      if (!(twin?.call(workspaceId, row, stays) ?? false)) row,
  ];
}

/// A row that moved with a joining and how it stood right after it.
typedef _Moved = ({DemoJoinPart part, String row, String after});

/// The joinings of the Demo, kept in memory. [recordOf] reads a record as it is now, null for none.
class DemoRecordJoinings implements RecordJoinings {
  DemoRecordJoinings({
    required this.recordOf,
    this.me = 'member-1',
    this.guard,
    this.parts = const [],
    this.refusedBy,
    this.mark,
    this.billed,
    this.enter,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// The kinds of rows that move; none in a test that only counts.
  final List<DemoJoinPart> parts;

  /// The reasons the stores of the Demo add against a joining, by the names of the server.
  final List<String> Function(String workspaceId, {required String stays, required String goes})? refusedBy;

  /// Whoever the business employs or employed, by id; null where nobody is employed. The employment belongs to the scope that
  /// is open, so each scope hands its own in.
  Future<Set<String>> Function(String workspaceId)? employees;

  /// Writes on the record [goes] that it went into [stays], or that it stands for itself again (null).
  final void Function(String workspaceId, String goes, String? stays)? mark;

  /// Whether a record has billing details, where its numbers can be written also when it has a login.
  final bool Function(String workspaceId, String id)? billed;

  /// Writes the numbers of a record by the server's names; an empty one is taken out. Null writes nothing.
  final void Function(String workspaceId, String id, Map<String, String> numbers)? enter;

  /// Which numbers the record that stays took over, by joining.
  final Map<String, List<String>> _taken = {};

  /// What moved, by joining.
  final Map<String, List<_Moved>> _moved = {};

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
    final employed = await _employed(workspaceId);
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
      oneStays: _way(workspaceId, stays: one, goes: other, employed: employed),
      otherStays: _way(workspaceId, stays: other, goes: one, employed: employed),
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
    final employed = await _employed(workspaceId);
    // the same request asked twice is answered once
    if (_answers[requestId] case final done?) return done;
    final way = _way(workspaceId, stays: stays, goes: goes, employed: employed);
    if (way.refused.isNotEmpty) throw recordJoinRefused(way.refused);
    if (way.revision != revision) throw recordJoinStale();
    final id = 'joining-$requestId';
    _moved[id] = [
      for (final part in parts)
        for (final row in part.moving(workspaceId, stays: stays, goes: goes)) _moveTo(workspaceId, part, row, stays),
    ];
    final from = _record(workspaceId, goes).fields;
    final taken = {for (final key in way.effect.takes) key: from[key]!};
    if (taken.isNotEmpty) enter?.call(workspaceId, stays, taken);
    _taken[id] = way.effect.takes;
    mark?.call(workspaceId, goes, stays);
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
    final moved = _moved[joiningId] ?? const <_Moved>[];
    final used = {
      ...?usedSince[joiningId],
      for (final m in moved)
        if (m.part.stands(workspaceId, m.row) != m.after) m.part.table,
    }.toList();
    if (used.isNotEmpty) throw recordJoinUsed(used);
    for (final m in moved) {
      m.part.move(workspaceId, m.row, held.goes);
    }
    _moved.remove(joiningId);
    // a number that is no longer that of the record it came from is somebody's own entry
    final now = _record(workspaceId, held.stays).fields;
    final source = _record(workspaceId, held.goes).fields;
    final back = {
      for (final key in _taken.remove(joiningId) ?? const <String>[])
        if (now[key] == source[key]) key: '',
    };
    if (back.isNotEmpty) enter?.call(workspaceId, held.stays, back);
    mark?.call(workspaceId, held.goes, null);
    _open[workspaceId]!.remove(held);
    _separations.add(requestId);
  }

  @override
  Future<List<RecordJoining>> open(String workspaceId) async => List.of(_open[workspaceId] ?? const []);

  @override
  Future<Map<String, String>> joinedInto(String workspaceId) async => {
    for (final j in _open[workspaceId] ?? const <RecordJoining>[]) j.goes: j.stays,
  };

  /// Writes [row] for the record [to] and remembers how it stands after it.
  _Moved _moveTo(String workspaceId, DemoJoinPart part, String row, String to) {
    part.move(workspaceId, row, to);
    return (part: part, row: row, after: part.stands(workspaceId, row));
  }

  /// Whoever is or was employed by the business.
  Future<Set<String>> _employed(String workspaceId) async => await employees?.call(workspaceId) ?? const {};

  /// The record [id], or the server's answer to one it does not know.
  DemoJoinRecord _record(String workspaceId, String id) =>
      recordOf(workspaceId, id) ?? (throw StateError('unknown record'));

  /// Whether the two records say different things under [key]; an empty value differs from nothing.
  bool _differ(DemoJoinRecord s, DemoJoinRecord g, String key) {
    String plain(DemoJoinRecord r) => (r.fields[key] ?? '').toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    return plain(s).isNotEmpty && plain(g).isNotEmpty && plain(s) != plain(g);
  }

  /// Every reason against joining [goes] into [stays], sorted as the server sorts them; none of the [employed] is joined.
  List<String> _reasons(
    String workspaceId, {
    required String stays,
    required String goes,
    required Set<String> employed,
  }) {
    if (stays == goes) return const ['same_record'];
    final (s, g) = (_record(workspaceId, stays), _record(workspaceId, goes));
    final joined = {for (final j in _open[workspaceId] ?? const <RecordJoining>[]) j.goes};
    return {
      if (joined.contains(stays) || joined.contains(goes)) 'joined',
      if (g.hasLogin)
        if (s.hasLogin) 'both_login' else 'login_goes',
      if (g.isMember) 'member_goes',
      if (stays == me || goes == me) 'own_record',
      for (final key in const ['vat_id', 'legal_id'])
        if (_differ(s, g, key)) key,
      if ((s.fields['company'] ?? '').isEmpty != (g.fields['company'] ?? '').isEmpty) 'person_and_company',
      if (employed.contains(stays) || employed.contains(goes)) 'works_here',
      ...?refusedBy?.call(workspaceId, stays: stays, goes: goes),
    }.toList()..sort();
  }

  /// What joining [goes] into [stays] would do, and what speaks against it, with the [employed] of the business.
  RecordJoinWay _way(
    String workspaceId, {
    required String stays,
    required String goes,
    required Set<String> employed,
  }) {
    final (s, g) = (_record(workspaceId, stays), _record(workspaceId, goes));
    final rows = {
      for (final part in parts)
        if (part.moving(workspaceId, stays: stays, goes: goes) case final ahead when ahead.isNotEmpty) part: ahead,
    };
    final moves = {...g.moves, for (final MapEntry(key: part, value: ahead) in rows.entries) part.kind: ahead.length};
    final stand = [
      for (final MapEntry(key: part, value: ahead) in rows.entries)
        for (final row in ahead) '$row ${part.stands(workspaceId, row)}',
    ];
    final lacks = [
      for (final key in const ['legal_id', 'vat_id'])
        if ((s.fields[key] ?? '').isEmpty && (g.fields[key] ?? '').isNotEmpty) key,
    ];
    // an account fills its own profile
    final takes = !s.hasLogin || (billed?.call(workspaceId, stays) ?? false);
    return RecordJoinWay(
      refused: _reasons(workspaceId, stays: stays, goes: goes, employed: employed),
      effect: RecordJoinEffect(
        moves: moves,
        invoices: g.invoices,
        pastClasses: g.pastClasses,
        takes: takes ? lacks : const [],
        apart: takes ? const [] : lacks,
      ),
      open: null,
      revision: '$stays|$goes|${s.fields}|${g.fields}|$moves|$stand',
    );
  }
}
