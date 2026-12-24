// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The holds on client records kept in memory, under the rules of the server: one hold in place for each record and one for
// the whole business, placed and released with a reason, read in pages by a key; and the policies a record can be put
// under. The records themselves are somebody else's: they are asked through [HoldableRecords].
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../../../core/text/collation.dart';
import '../../../core/time/business_day.dart';
import '../domain/client_record.dart';
import '../domain/client_record_holds.dart';
import 'in_memory_client_record_disposal.dart';

/// What the holds and the naming of a policy ask of whoever keeps the records.
abstract interface class HoldableRecords implements DisposableRecords {
  /// Every policy of the business, retired ones and those to come among them.
  Iterable<DisposalPolicy> policiesOf(String workspaceId);

  /// Puts a record under [policy] in the version it has now, as a new revision of the record.
  void putUnder(String workspaceId, String recordId, DisposalPolicy policy);
}

/// One hold as the store keeps it; a released one stays, as on the server.
class _Hold {
  _Hold({required this.id, required this.workspaceId, required this.recordId, required this.reason, required this.by, required this.at});

  final String id;
  final String workspaceId;

  /// The record it keeps; null for the whole business.
  final String? recordId;
  final String reason;

  /// The member who placed it.
  final String by;
  final DateTime at;
  bool released = false;
}

/// The holds over records kept in memory.
class InMemoryClientRecordHolds implements ClientRecordHoldsRepository {
  /// [now] stamps a hold and, with [timezoneOf], makes the business's day; [writer] is the member who acts, [nameOf] a
  /// member's name, and [mayAdminister] says whether the page is open to the person, asked again at every call.
  InMemoryClientRecordHolds({
    required this._records,
    required this._now,
    required this._timezoneOf,
    required this._writer,
    this._nameOf,
    bool Function(String workspaceId)? mayAdminister,
  }) : _mayAdminister = mayAdminister ?? ((_) => true);

  final HoldableRecords _records;
  final DateTime Function() _now;
  final String? Function(String workspaceId) _timezoneOf;
  final String Function() _writer;
  final String? Function(String workspaceId, String memberId)? _nameOf;
  final bool Function(String workspaceId) _mayAdminister;
  final List<_Hold> _holds = [];

  /// request id -> who sent it and what it asked.
  final Map<String, (String, String)> _requests = {};

  /// How many holds one page has, as on the server.
  static const holdsPerPage = 50;

  /// The refusal [code] with its [detail], as the server raises it.
  static PostgrestException _refused(String code, [String? detail]) =>
      PostgrestException(message: 'client record holds: $code', code: code, details: detail);

  /// Refuses whoever may not administer the records, at every call.
  void _door(String workspaceId) {
    if (!_mayAdminister(workspaceId)) throw _refused(DkCode.dkn01);
  }

  /// Does [act] once for [requestId]: the same request again does nothing more, another one under its id is refused, and
  /// a refused one leaves the id free.
  void _once(String workspaceId, String requestId, List<Object?> asked, void Function() act) {
    final digest = [workspaceId, ...asked].join('\x1f');
    if (_requests[requestId] case (final by, final before)?) {
      if (by != _writer()) throw _refused(DkCode.dkg31);
      if (before != digest) throw _refused(DkCode.dkg07);
      return;
    }
    act();
    _requests[requestId] = (_writer(), digest);
  }

  /// Refuses a [reason] the server would not take.
  static void _needReason(String reason) {
    if (reason.isEmpty || reason.length > ClientRecordLimits.holdReason) throw _refused(DkCode.dkx07, 'hold_reason');
  }

  /// The holds in place in the business.
  Iterable<_Hold> _inPlace(String workspaceId) => _holds.where((h) => h.workspaceId == workspaceId && !h.released);

  /// Whether a hold on the record [recordId] or on the whole business stands.
  bool isHeld(String workspaceId, String recordId) =>
      _inPlace(workspaceId).any((h) => h.recordId == null || h.recordId == recordId);

  /// The record [recordId] as its keeper has it; null for one that is gone.
  DisposableRecord? _record(String workspaceId, String? recordId) =>
      _records.recordsOf(workspaceId).where((r) => r.recordId == recordId).firstOrNull;

  /// The order of the list: the hold on the business, then by time, and by id where the time is the same.
  static int _order(_Hold a, _Hold b) {
    if ((a.recordId == null) != (b.recordId == null)) return a.recordId == null ? -1 : 1;
    return _byKey((at: a.at, id: a.id), (at: b.at, id: b.id));
  }

  /// Which of two keys stands first.
  static int _byKey(({DateTime at, String id}) a, ({DateTime at, String id}) b) {
    final byTime = a.at.compareTo(b.at);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  }

  /// The time and the id a page's key names.
  static ({DateTime at, String id}) _pageKey(Object after) {
    if (after case {'placed_at': final String at, 'id': final String id}) {
      if (DateTime.tryParse(at) case final time?) return (at: time, id: id);
    }
    throw _refused(DkCode.dko01, 'page_key');
  }

  @override
  Future<ClientRecordHoldsPage> holds(String workspaceId, {Object? after}) async {
    _door(workspaceId);
    final key = after == null ? null : _pageKey(after);
    final found = [
      for (final h in _inPlace(workspaceId))
        if (key == null || (h.recordId != null && _byKey((at: h.at, id: h.id), key) > 0)) h,
    ]..sort(_order);
    final page = found.take(holdsPerPage).toList();
    return ClientRecordHoldsPage(
      items: [for (final h in page) _told(h)],
      next: found.length > holdsPerPage ? {'placed_at': page.last.at.toUtc().toIso8601String(), 'id': page.last.id} : null,
    );
  }

  /// [h] as the list shows it.
  ClientRecordHold _told(_Hold h) {
    final record = _record(h.workspaceId, h.recordId);
    return ClientRecordHold(
      id: h.id,
      scope: h.recordId == null ? HoldScope.business : HoldScope.record,
      placedByName: _nameOf?.call(h.workspaceId, h.by) ?? '',
      placedAt: h.at,
      reason: h.reason,
      record: record == null
          ? null
          : HeldRecord(
              recordId: record.recordId,
              memberId: record.memberId,
              memberName: record.memberName,
              category: record.category,
              createdAt: record.createdAt,
              state: record.state,
            ),
    );
  }

  @override
  Future<List<NamablePolicy>> policies(String workspaceId) async {
    _door(workspaceId);
    final today = businessDateOf(_now(), _timezoneOf(workspaceId));
    return [
      for (final p in _records.policiesOf(workspaceId))
        if (p.periodMonths case final months? when !p.retired && !p.effectiveFrom.isAfter(today))
          NamablePolicy(id: p.id, name: p.name, category: p.category, periodMonths: months, action: p.action),
    ]..sort((a, b) {
      final byName = compareNames(a.name, b.name);
      return byName != 0 ? byName : a.id.compareTo(b.id);
    });
  }

  @override
  Future<void> place(
    String workspaceId, {
    required String? recordId,
    required String reason,
    required String requestId,
  }) async {
    _door(workspaceId);
    final said = reason.trim();
    _once(workspaceId, requestId, ['place', recordId, said], () {
      if (recordId != null && _record(workspaceId, recordId) == null) throw _refused(DkCode.dkx07, 'hold_record');
      _needReason(said);
      if (_inPlace(workspaceId).any((h) => h.recordId == recordId)) throw _refused(DkCode.dkx07, 'hold_in_place');
      _holds.add(_Hold(
        id: 'client-hold-${'${_holds.length}'.padLeft(6, '0')}',
        workspaceId: workspaceId,
        recordId: recordId,
        reason: said,
        by: _writer(),
        at: _now(),
      ));
    });
  }

  @override
  Future<void> release(String workspaceId, String holdId, {required String reason, required String requestId}) async {
    _door(workspaceId);
    final said = reason.trim();
    _once(workspaceId, requestId, ['release', holdId, said], () {
      _needReason(said);
      final hold = _inPlace(workspaceId).where((h) => h.id == holdId).firstOrNull;
      if (hold == null) throw _refused(DkCode.dkx07, 'hold_unknown');
      hold.released = true;
    });
  }

  /// This store knows the administrator's way alone: whoever only writes the records names no policy on the page it is for.
  @override
  Future<void> namePolicy(
    String workspaceId,
    String recordId, {
    required int revision,
    required String policyId,
    required String requestId,
  }) async {
    _door(workspaceId);
    final record = _record(workspaceId, recordId);
    // a record that is gone reads as one that is closed
    if (record == null) throw _refused(DkCode.dkn01);
    _once(workspaceId, requestId, ['policy', recordId, revision, policyId], () {
      if (record.eraseAskedAt != null) throw _refused(DkCode.dko01, 'record_archived');
      if (record.revision != revision) throw _refused(DkCode.dko05, 'record_changed');
      final policy = _records.policiesOf(workspaceId).where((p) => p.id == policyId && !p.retired).firstOrNull;
      if (policy == null || policy.category != record.category) throw _refused(DkCode.dkx06, 'policy');
      _records.putUnder(workspaceId, recordId, policy);
    });
  }
}
