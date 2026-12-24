// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4182 (CR1) -- a customer's client record as the server answers it: the record (its purpose, category, state and
// revision) and the latest revision of each note the reader may read. A note is its revisions: an edit adds one over
// the revision it was read at, and never overwrites another. Pure Dart: what the server sent, read once, an unknown
// word kept as unknown.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// The bounds the server holds a record to (`client_records`, `client_record_note_revisions`), so that a draft that
/// cannot be stored is refused before it is sent. They are the columns' checks, not a choice of the business.
abstract final class ClientRecordLimits {
  /// The longest purpose of a record and of a consent.
  static const purpose = 200;

  /// The longest note.
  static const noteBody = 20000;

  /// The longest version of a consent's document.
  static const documentVersion = 100;

  /// The longest evidence of a consent recorded by staff.
  static const evidence = 500;

  /// The longest reason of an export.
  static const exportReason = 500;

  /// The longest reason a hold is placed or released with.
  static const holdReason = 500;
}

/// Whether a record or a note is ordinary or sensitive: a sensitive note is read only by its author, an assigned
/// practitioner and the record administrator, and lives in a sensitive record kept under a policy.
enum ClientRecordCategory {
  operational('operational'),
  sensitive('sensitive'),

  /// A word this app does not know: shown as it is, allowing no action.
  unknown('');

  const ClientRecordCategory(this.wire);

  final String wire;

  static ClientRecordCategory fromWire(String? raw) => switch (raw) {
    'operational' => operational,
    'sensitive' => sensitive,
    _ => unknown,
  };
}

/// A record's lifecycle: an archived record keeps its notes and takes no new one.
enum ClientRecordState {
  active('active'),
  archived('archived'),
  unknown('');

  const ClientRecordState(this.wire);

  final String wire;

  static ClientRecordState fromWire(String? raw) => switch (raw) {
    'active' => active,
    'archived' => archived,
    _ => unknown,
  };
}

/// One record of a customer as a list shows it: no note.
class ClientRecordSummary {
  const ClientRecordSummary({
    required this.id,
    required this.purpose,
    required this.category,
    required this.state,
    required this.revision,
    required this.reviewNeeded,
  });

  factory ClientRecordSummary.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'client_records_of_v1');
    return ClientRecordSummary(
      id: r.string('id'),
      purpose: r.stringOr('purpose'),
      category: ClientRecordCategory.fromWire(r.stringOrNull('category')),
      state: ClientRecordState.fromWire(r.stringOrNull('state')),
      revision: r.integer('revision'),
      reviewNeeded: r.boolOr('review_needed', fallback: false),
    );
  }

  final String id;
  final String purpose;
  final ClientRecordCategory category;
  final ClientRecordState state;

  /// The revision the record was read at: an edit of the record names it.
  final int revision;

  /// Kept under no retention policy: never disposed of, listed for review.
  final bool reviewNeeded;
}

/// The latest revision of one note.
class ClientNote {
  const ClientNote({
    required this.noteId,
    required this.revision,
    required this.category,
    required this.body,
    required this.authorMemberId,
    required this.writtenByMemberId,
    required this.writtenAt,
  });

  factory ClientNote.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'client_record_read_v1.notes');
    return ClientNote(
      noteId: r.string('note_id'),
      revision: r.integer('revision'),
      category: ClientRecordCategory.fromWire(r.stringOrNull('category')),
      body: r.stringOr('body'),
      authorMemberId: r.string('author_member_id'),
      writtenByMemberId: r.string('written_by_member_id'),
      writtenAt: r.dateTime('written_at'),
    );
  }

  final String noteId;

  /// The revision read: a correction names it, and is refused when another was written since.
  final int revision;
  final ClientRecordCategory category;
  final String body;

  /// Who wrote the note first: the note stays theirs whoever corrects it.
  final String authorMemberId;

  /// Who wrote this revision.
  final String writtenByMemberId;
  final DateTime writtenAt;
}

/// One record with the notes its reader may read; reading it was recorded on the server.
class ClientRecord {
  const ClientRecord({required this.summary, required this.memberId, required this.notes});

  factory ClientRecord.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'client_record_read_v1');
    return ClientRecord(
      summary: ClientRecordSummary(
        id: r.string('id'),
        purpose: r.stringOr('purpose'),
        category: ClientRecordCategory.fromWire(r.stringOrNull('category')),
        state: ClientRecordState.fromWire(r.stringOrNull('state')),
        revision: r.integer('revision'),
        reviewNeeded: r.boolOr('review_needed', fallback: false),
      ),
      memberId: r.string('member_id'),
      notes: [for (final n in r.list('notes')) ClientNote.fromJson(n)],
    );
  }

  final ClientRecordSummary summary;

  /// The customer the record is about.
  final String memberId;
  final List<ClientNote> notes;
}
