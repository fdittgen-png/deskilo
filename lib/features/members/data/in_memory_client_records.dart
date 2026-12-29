// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4182 (CR1) -- the client records kept in memory (the Demo's), under the rules the server of 1197 applies: one
// answer per request id, a note written over the revision read, a sensitive record kept under a policy, an archived
// record taking no note, consents versioned per purpose and a withdrawal only of a consent given. Nothing is deleted.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/client_consent.dart';
import '../domain/client_record.dart';
import '../domain/client_record_reads.dart';
import '../domain/client_record_repository.dart';

class _Record {
  _Record(this.summary, this.memberId, this.author, {required this.createdAt, this.policyId})
    // the store knows no terms: a record starts under the first version of its policy
    : policyVersion = policyId == null ? null : 1;

  ClientRecordSummary summary;
  final DateTime createdAt;

  /// The policy it is kept under, with the version it was put under; null for none.
  String? policyId;
  int? policyVersion;
  final String memberId;

  /// The member who opened it: the record stays open to them.
  final String author;

  /// note id -> its revisions, oldest first.
  final notes = <String, List<ClientNote>>{};
}

/// A record as the store keeps it, for whoever judges how long it is kept: no purpose and no note.
typedef StoredClientRecord = ({
  ClientRecordSummary summary,
  String memberId,
  DateTime createdAt,
  String? policyId,
  int? policyVersion,
  int noteRevisions,
  DateTime? lastNoteAt,
});

/// One read as the store keeps it. The reader is named when the list is asked, as on the server.
typedef _Read = ({
  String id,
  String workspaceId,
  String memberId,
  String readerId,
  String kind,
  String ground,
  String? recordId,
  List<String> revisionIds,
  DateTime at,
});

/// What is kept of one export: what the first answer said, not what it held.
typedef _Export = ({String id, String by, String reason, DateTime at});

class InMemoryClientRecords implements ClientRecordRepository {
  /// [now] stamps each note revision; [writer] names the member who writes it. [teaches] says whether that member teaches
  /// a client: somebody else's record is closed to whoever does not, an organiser among them. Null opens every record.
  /// [held] names the rights that member holds in a business, asked again at every call; null holds them all. [nameOf]
  /// is a reader's name, null once their account carries none. [isClient] says whether the business has a client.
  InMemoryClientRecords({
    DateTime Function()? now,
    String Function()? writer,
    this._teaches,
    this._held,
    this._nameOf,
    this._isClient,
  })
    : _now = now ?? DateTime.now,
      _writer = writer ?? (() => 'demo-member');

  final DateTime Function() _now;
  final String Function() _writer;
  final bool Function(String workspaceId, String memberId)? _teaches;
  final Set<ClientRecordRight> Function(String workspaceId)? _held;
  final String? Function(String workspaceId, String memberId)? _nameOf;
  final bool Function(String workspaceId, String memberId)? _isClient;

  /// Every read, in the order it was made.
  final List<_Read> _reads = [];

  /// request id -> the export made under it.
  final Map<String, _Export> _exports = {};

  /// How many reads one page of the list holds, as on the server.
  static const readsPerPage = 50;

  /// workspace -> record id -> record.
  final Map<String, Map<String, _Record>> _records = {};

  /// workspace -> member -> every consent version.
  final Map<String, Map<String, List<ClientConsent>>> _consents = {};

  /// request id -> what it asked, what it answered.
  final Map<String, (String, Object)> _requests = {};
  int _next = 0;

  static PostgrestException _refused(String code, String message, [String? detail]) =>
      PostgrestException(message: 'client record: $message', code: code, details: detail);

  Map<String, _Record> _of(String workspaceId) => _records.putIfAbsent(workspaceId, () => {});

  /// Every record of the business, whoever asks: for the store of the disposal, which has a door of its own.
  Iterable<StoredClientRecord> stored(String workspaceId) => [
    for (final r in _of(workspaceId).values)
      (
        summary: r.summary,
        memberId: r.memberId,
        createdAt: r.createdAt,
        policyId: r.policyId,
        policyVersion: r.policyVersion,
        noteRevisions: r.notes.values.fold(0, (sum, revisions) => sum + revisions.length),
        lastNoteAt: r.notes.values.expand((all) => all).fold<DateTime?>(
          null,
          (latest, n) => latest == null || n.writtenAt.isAfter(latest) ? n.writtenAt : latest,
        ),
      ),
  ];

  /// Who wrote in the records about the client [memberId]: their authors and those of their notes. Null without a record.
  Set<String>? writersAbout(String workspaceId, String memberId) {
    final about = _of(workspaceId).values.where((r) => r.memberId == memberId);
    if (about.isEmpty) return null;
    return {
      for (final r in about) ...{r.author, for (final revisions in r.notes.values) revisions.last.authorMemberId},
    };
  }

  /// Takes the record [recordId] out, with its notes: of one made anonymous nothing leads to its client any more either.
  void remove(String workspaceId, String recordId) => _of(workspaceId).remove(recordId);

  /// Changes the record [recordId] as a new revision: its [state], or the policy it is kept under.
  void change(String workspaceId, String recordId, {ClientRecordState? state, ({String id, int version})? policy}) {
    final r = _of(workspaceId)[recordId]!;
    if (policy != null) {
      r
        ..policyId = policy.id
        ..policyVersion = policy.version;
    }
    r.summary = ClientRecordSummary(
      id: r.summary.id,
      purpose: r.summary.purpose,
      category: r.summary.category,
      state: state ?? r.summary.state,
      revision: r.summary.revision + 1,
      reviewNeeded: r.policyId == null,
    );
  }

  /// Whether the person holds [right] in the business now.
  bool _may(String workspaceId, ClientRecordRight right) => _held?.call(workspaceId).contains(right) ?? true;

  /// The ground on which what [author] wrote of the client [memberId] in [category] is open to the person, or null.
  ClientRecordGround? _ground(String workspaceId, String memberId, ClientRecordCategory category, String? author) {
    // without rights to ask, whoever reads is the author or a teacher
    if (_held != null) {
      if (_may(workspaceId, ClientRecordRight.administer)) return ClientRecordGround.administrator;
      if (!_may(workspaceId, ClientRecordRight.read)) return null;
    }
    if (author == _writer()) return ClientRecordGround.author;
    if (_held != null && category != ClientRecordCategory.operational) return null;
    return (_teaches?.call(workspaceId, memberId) ?? true) ? ClientRecordGround.appointmentUpcoming : null;
  }

  /// Whether the reader may open [r]: they administer the records, they wrote it, or they teach its client.
  bool _opens(String workspaceId, _Record r) =>
      _ground(workspaceId, r.memberId, r.summary.category, r.author) != null;

  /// Keeps one read; its id tells two reads of the same time apart.
  void _keepRead(
    String workspaceId,
    String memberId,
    ClientRecordReadKind kind,
    ClientRecordGround ground, {
    String? recordId,
    Iterable<ClientNote> notes = const [],
  }) => _reads.add((
    id: 'client-read-${'${_reads.length}'.padLeft(9, '0')}',
    workspaceId: workspaceId,
    memberId: memberId,
    readerId: _writer(),
    kind: kind.name,
    ground: ground.wire,
    recordId: recordId,
    revisionIds: [for (final n in notes) '${n.noteId}-${n.revision}'],
    at: _now(),
  ));

  _Record _record(String workspaceId, String recordId) {
    final r = _of(workspaceId)[recordId];
    // a record that is closed reads as one that is not there
    if (r == null || !_opens(workspaceId, r)) throw _refused(DkCode.dkn01, 'closed');
    return r;
  }

  T _once<T extends Object>(String requestId, String body, T Function() act) {
    final seen = _requests[requestId];
    if (seen != null) {
      if (seen.$1 != body) throw _refused(DkCode.dkg07, 'request id reused for another request');
      return seen.$2 as T;
    }
    final answer = act();
    _requests[requestId] = (body, answer);
    return answer;
  }

  @override
  Future<List<ClientRecordSummary>> recordsOf(String workspaceId, String memberId) async {
    final open = [
      for (final r in _of(workspaceId).values)
        if (r.memberId == memberId && _opens(workspaceId, r)) r,
    ];
    final ground =
        _ground(workspaceId, memberId, ClientRecordCategory.operational, null) ??
        (open.isEmpty ? null : ClientRecordGround.author);
    if (ground == null) {
      if (_held != null) throw _refused(DkCode.dkn01, 'closed');
      return const [];
    }
    _keepRead(workspaceId, memberId, ClientRecordReadKind.records, ground);
    return [for (final r in open) r.summary];
  }

  @override
  Future<ClientRecord> read(String workspaceId, String recordId) async {
    final r = _record(workspaceId, recordId);
    final notes = [
      for (final revisions in r.notes.values)
        if (_ground(workspaceId, r.memberId, revisions.last.category, revisions.first.authorMemberId) != null)
          revisions.last,
    ];
    final ground = _ground(workspaceId, r.memberId, r.summary.category, r.author)!;
    _keepRead(workspaceId, r.memberId, ClientRecordReadKind.record, ground, recordId: recordId, notes: notes);
    return ClientRecord(summary: r.summary, memberId: r.memberId, notes: notes);
  }

  @override
  Future<List<ClientConsent>> consentsOf(String workspaceId, String memberId) async {
    final ground = _writer() == memberId
        ? ClientRecordGround.subject
        : _may(workspaceId, ClientRecordRight.recordConsent)
        ? ClientRecordGround.consentStaff
        : _ground(workspaceId, memberId, ClientRecordCategory.operational, null);
    if (ground == null) throw _refused(DkCode.dkn01, 'closed');
    _keepRead(workspaceId, memberId, ClientRecordReadKind.consents, ground);
    return [...?_consents[workspaceId]?[memberId]];
  }

  @override
  Future<String> create(
    String workspaceId, {
    required String memberId,
    required String purpose,
    required ClientRecordCategory category,
    String? policyId,
    required String requestId,
  }) async => _once(requestId, '$workspaceId|$memberId|$purpose|${category.wire}|$policyId', () {
    final trimmed = purpose.trim();
    if (trimmed.isEmpty || trimmed.length > ClientRecordLimits.purpose || category == ClientRecordCategory.unknown) {
      throw _refused(DkCode.dko01, 'invalid', 'invalid');
    }
    if (category == ClientRecordCategory.sensitive && policyId == null) {
      throw _refused(DkCode.dkx06, 'a sensitive record is kept under a policy', 'policy_required');
    }
    final id = '$workspaceId-client-record-${_next++}';
    _of(workspaceId)[id] = _Record(
      ClientRecordSummary(
        id: id,
        purpose: trimmed,
        category: category,
        state: ClientRecordState.active,
        revision: 1,
        reviewNeeded: policyId == null,
      ),
      memberId,
      _writer(),
      createdAt: _now(),
      policyId: policyId,
    );
    return id;
  });

  @override
  Future<int> writeNote(String workspaceId, ClientNoteDraft draft, {required String requestId}) async => _once(
    requestId,
    '$workspaceId|${draft.recordId}|${draft.noteId}|${draft.expectedRevision}|${draft.category.wire}|${draft.body}',
    () {
      final r = _record(workspaceId, draft.recordId);
      if (!draft.sendable) throw _refused(DkCode.dko01, 'invalid', 'invalid');
      if (r.summary.state == ClientRecordState.archived) {
        throw _refused(DkCode.dko01, 'the record is archived', 'record_archived');
      }
      if (draft.category == ClientRecordCategory.sensitive && r.summary.category != ClientRecordCategory.sensitive) {
        throw _refused(DkCode.dkx06, 'a sensitive note lives in a sensitive record', 'policy_required');
      }
      final revisions = r.notes[draft.noteId] ?? [];
      if (revisions.length != draft.expectedRevision) {
        throw _refused(DkCode.dko05, 'the note changed since it was read', 'note_changed');
      }
      r.notes[draft.noteId] = revisions;
      final writer = _writer();
      revisions.add(
        ClientNote(
          noteId: draft.noteId,
          revision: revisions.length + 1,
          category: draft.category,
          body: draft.body,
          authorMemberId: revisions.isEmpty ? writer : revisions.first.authorMemberId,
          writtenByMemberId: writer,
          writtenAt: _now(),
        ),
      );
      return revisions.length;
    },
  );

  @override
  Future<int> recordConsent(
    String workspaceId,
    String memberId,
    ConsentDraft draft, {
    required int expectedVersion,
    required String requestId,
  }) async => _once(
    requestId,
    '$workspaceId|$memberId|${draft.purpose}|${draft.documentVersion}|${draft.decision.wire}|$expectedVersion|'
        '${draft.evidence}',
    () {
      final all = _consents.putIfAbsent(workspaceId, () => {}).putIfAbsent(memberId, () => []);
      final problems = checkConsent(draft, byStaff: draft.evidence != null, consents: all);
      if (problems.contains(ConsentProblem.nothingToWithdraw)) {
        throw _refused(DkCode.dko01, 'only a consent given is withdrawn', 'nothing_to_withdraw');
      }
      if (problems.isNotEmpty || draft.decision == ConsentDecision.unknown) {
        throw _refused(DkCode.dko01, 'invalid', 'invalid');
      }
      final latest = latestConsent(all, draft.purpose)?.version ?? 0;
      if (latest != expectedVersion) {
        throw _refused(DkCode.dko05, 'the consent changed since it was read', 'consent_changed');
      }
      all.add(
        ClientConsent(
          purpose: draft.purpose.trim(),
          documentVersion: draft.documentVersion.trim(),
          version: latest + 1,
          decision: draft.decision,
          source: draft.evidence == null ? ConsentSource.subject : ConsentSource.staff,
          evidence: draft.evidence?.trim(),
        ),
      );
      return latest + 1;
    },
  );

  @override
  Future<ClientRecordReadsPage> reads(String workspaceId, ClientRecordReadsBy by, String id, {Object? after}) async {
    if (!_may(workspaceId, ClientRecordRight.audit)) throw _refused(DkCode.dkn01, 'closed');
    final key = after == null ? null : _pageKey(after);
    final found = [
      for (final r in _reads)
        if (r.workspaceId == workspaceId &&
            (by == ClientRecordReadsBy.client ? r.memberId : r.readerId) == id &&
            (key == null || _order((at: r.at, id: r.id), key) < 0))
          r,
    ]..sort((a, b) => _order((at: b.at, id: b.id), (at: a.at, id: a.id)));
    final page = found.take(readsPerPage).toList();
    return ClientRecordReadsPage.fromJson({
      'items': [
        for (final r in page)
          {
            'id': r.id,
            'read_at': r.at.toUtc().toIso8601String(),
            'member_id': r.memberId,
            'reader_member_id': r.readerId,
            'reader_name': _nameOf?.call(workspaceId, r.readerId),
            'reach': r.ground,
            'read_kind': r.kind,
            'record_id': r.recordId,
            'revision_ids': r.revisionIds,
          },
      ],
      'next': found.length > readsPerPage
          ? {'read_at': page.last.at.toUtc().toIso8601String(), 'id': page.last.id}
          : null,
    });
  }

  /// The time and the id a page's key names.
  static ({DateTime at, String id}) _pageKey(Object after) {
    if (after case {'read_at': final String at, 'id': final String id}) {
      final time = DateTime.tryParse(at);
      if (time != null) return (at: time, id: id);
    }
    throw _refused(DkCode.dko01, 'the next page is asked by the key the last one gave', 'page_key');
  }

  /// The order of two reads: by time, and by id where the time is the same.
  static int _order(({DateTime at, String id}) a, ({DateTime at, String id}) b) {
    final byTime = a.at.compareTo(b.at);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  }

  @override
  Future<ClientRecordExport> export(
    String workspaceId, {
    required String memberId,
    required String reason,
    required String requestId,
  }) async {
    if (!_may(workspaceId, ClientRecordRight.administer) ||
        !(_isClient?.call(workspaceId, memberId) ?? true)) {
      throw _refused(DkCode.dkn01, 'closed');
    }
    final trimmed = reason.trim();
    final me = _writer();
    final seen = _exports[requestId];
    if (seen != null && seen.by != me) throw _refused(DkCode.dkg31, 'request id used by someone else');
    // only the export's id is kept with the request: what it answers is built again from the records as they are
    final id = _once(requestId, 'export|$workspaceId|$memberId|$trimmed', () {
      if (trimmed.isEmpty || trimmed.length > ClientRecordLimits.exportReason) {
        throw _refused(DkCode.dko01, 'an export names its reason', 'export_reason');
      }
      return 'client-export-${_exports.length + 1}';
    });
    final kept = _exports.putIfAbsent(requestId, () => (id: id, by: me, reason: trimmed, at: _now()));
    final records = [
      for (final r in _of(workspaceId).values)
        if (r.memberId == memberId) r,
    ];
    final revisions = [
      for (final r in records)
        for (final n in r.notes.values) ...n,
    ];
    _keepRead(workspaceId, memberId, ClientRecordReadKind.export, ClientRecordGround.administrator, notes: revisions);
    return ClientRecordExport.fromJson({
      'id': kept.id,
      'member_id': memberId,
      'exported_at': kept.at.toUtc().toIso8601String(),
      'reason': kept.reason,
      'replayed': seen != null,
      'records': [
        for (final r in records)
          {
            'id': r.summary.id,
            'purpose': r.summary.purpose,
            'category': r.summary.category.wire,
            'state': r.summary.state.wire,
            'revision': r.summary.revision,
            'author_member_id': r.author,
          },
      ],
      'notes': [
        for (final r in records)
          for (final n in r.notes.values.expand((all) => all))
            {
              'record_id': r.summary.id,
              'note_id': n.noteId,
              'revision': n.revision,
              'category': n.category.wire,
              'body': n.body,
              'author_member_id': n.authorMemberId,
              'written_by_member_id': n.writtenByMemberId,
              'written_at': n.writtenAt.toUtc().toIso8601String(),
            },
      ],
      'consents': [
        for (final c in _consents[workspaceId]?[memberId] ?? const <ClientConsent>[])
          {
            'purpose': c.purpose,
            'document_version': c.documentVersion,
            'version': c.version,
            'decision': c.decision.wire,
            'source': c.source == ConsentSource.staff ? 'staff' : 'subject',
            'evidence': c.evidence,
          },
      ],
      'assignments': const <Object?>[],
      'left_out': const [
        {'what': 'holds', 'note': 'whether the business has to keep a record longer is never part of an export'},
        {'what': 'reads', 'note': 'who read a record is in the export the person makes of their own data'},
      ],
    });
  }
}
