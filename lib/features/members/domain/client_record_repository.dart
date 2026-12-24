// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4182 (CR1) -- the door to a business's client records. Every read is recorded by the server; every write carries
// the request id the app drew for the action, so a write sent again after a lost answer acts once, and names the
// revision it was read at where it changes something. A refusal names no record: the page is closed, whatever the
// reason.
import '../../../core/codes/dk_code.dart';
import 'client_consent.dart';
import 'client_record.dart';
import 'client_record_reads.dart';

/// Why the server refused a client record command, read from its code and detail.
enum ClientRecordRefusal {
  /// The page is closed to the person: no right, out of reach, the feature off, or no such record. Nothing more is said.
  closed,

  /// Someone wrote a newer revision since it was read: read again, then edit.
  changed,

  /// A sensitive record or note needs a retention policy of its kind.
  policyRequired,

  /// The record is archived and takes no new note.
  archived,

  /// Only a consent given is withdrawn.
  nothingToWithdraw,

  /// A rule of the record the form should have caught.
  invalid,

  /// A code this app does not word.
  other;

  /// The refusal [code] with its [details] (the server's detail text) stand for.
  static ClientRecordRefusal of(String? code, String? details) => switch ((code, details)) {
    (DkCode.dkn01, _) => closed,
    (DkCode.dko05, _) => changed,
    (DkCode.dkx06, _) => policyRequired,
    (DkCode.dko01, 'record_archived') => archived,
    (DkCode.dko01, 'nothing_to_withdraw') => nothingToWithdraw,
    (DkCode.dko01, _) => invalid,
    _ => other,
  };
}

/// A note about to be written: a new one ([expectedRevision] 0) or a correction of the revision read.
class ClientNoteDraft {
  const ClientNoteDraft({
    required this.recordId,
    required this.noteId,
    required this.expectedRevision,
    required this.category,
    required this.body,
  });

  final String recordId;

  /// Drawn by the app for a new note, so that a note sent again is the same note.
  final String noteId;
  final int expectedRevision;
  final ClientRecordCategory category;
  final String body;

  /// Whether it may be sent: something to say, within the bound, in a known category.
  bool get sendable =>
      body.trim().isNotEmpty && body.length <= ClientRecordLimits.noteBody && category != ClientRecordCategory.unknown;
}

/// The rights on the client records that open something to read, as the store kept in memory asks for them.
enum ClientRecordRight { read, administer, recordConsent, audit }

/// What the person may do on a customer's client records, as their rights say; the server decides again.
class ClientRecordRights {
  const ClientRecordRights({
    required this.canWrite,
    required this.canRecordConsent,
    required this.isCustomer,
    this.seesRecords = true,
    this.canAudit = false,
    this.canExport = false,
  });

  /// Reads the records and the consents. False for a person who may only see who read: nothing of a record is asked.
  final bool seesRecords;

  /// Sees who read the client's record (auditClientRecords).
  final bool canAudit;

  /// Exports the record for the client (administerClientRecords).
  final bool canExport;

  /// Opens records and writes notes (writeClientRecords).
  final bool canWrite;

  /// Records a consent for the customer (recordClientConsent).
  final bool canRecordConsent;

  /// The person is the customer themself: they record their own consent.
  final bool isCustomer;
}

abstract interface class ClientRecordRepository {
  /// The records of the customer [memberId] the reader may open.
  Future<List<ClientRecordSummary>> recordsOf(String workspaceId, String memberId);

  /// One record with the notes the reader may read.
  Future<ClientRecord> read(String workspaceId, String recordId);

  /// Every version of the customer's consents.
  Future<List<ClientConsent>> consentsOf(String workspaceId, String memberId);

  /// Creates a record; answers its id.
  Future<String> create(
    String workspaceId, {
    required String memberId,
    required String purpose,
    required ClientRecordCategory category,
    String? policyId,
    required String requestId,
  });

  /// Writes [draft]; answers the revision written.
  Future<int> writeNote(String workspaceId, ClientNoteDraft draft, {required String requestId});

  /// Records [draft] for [memberId] over the latest version read ([expectedVersion], 0 for none); answers the version.
  Future<int> recordConsent(
    String workspaceId,
    String memberId,
    ConsentDraft draft, {
    required int expectedVersion,
    required String requestId,
  });

  /// One page of who read the record of the client [id], or of what the reader [id] read, newest first. [after] is the
  /// key the page before gave, null for the first. Asking for the list is no read of a record.
  Future<ClientRecordReadsPage> reads(String workspaceId, ClientRecordReadsBy by, String id, {Object? after});

  /// Exports the record of the client [memberId] for the client, with the [reason]. The same [requestId] is the same
  /// export; every answer is a read of its own.
  Future<ClientRecordExport> export(
    String workspaceId, {
    required String memberId,
    required String reason,
    required String requestId,
  });
}
