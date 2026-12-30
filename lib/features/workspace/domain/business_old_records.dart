// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The old records of a business that moved, as its owner and the operator of the old server read them. Pure.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// How far the question about the old records is.
enum OldRecordsState {
  /// The business has not moved, or it came back.
  none,

  /// The question comes later.
  waits,

  /// The question comes within seven days.
  soon,

  /// The owner is asked.
  asks,

  /// The owner said yes; it can be taken back.
  agreed,

  /// The deletion has begun, or is done.
  runs;

  /// The state of the word [name] of the server. A word this app does not know is a failed read, never "nothing to do".
  static OldRecordsState fromWire(String name) =>
      values.asNameMap()[name] ?? (throw FormatException('business_old_records_v1: unknown state "$name"'));
}

/// What the owner reads before the answer.
@immutable
class OldRecords {
  const OldRecords({
    required this.state,
    this.name = '',
    this.address = '',
    this.movedAt,
    this.asksAt,
    this.goesAt,
    this.copiedAt,
    this.rows = 0,
    this.files = 0,
    this.people = 0,
    this.fileLines = 0,
    this.fileReady = false,
    this.realName,
  });

  /// The deletion has begun: the server knows nobody of the business any more, only that it is at [address].
  const OldRecords.gone(String address) : this(state: OldRecordsState.runs, address: address);

  /// The answer of `business_old_records_v1` and of each step of the owner.
  factory OldRecords.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'business_old_records_v1');
    final state = OldRecordsState.fromWire(r.string('state'));
    if (state == OldRecordsState.none) return const OldRecords(state: OldRecordsState.none);
    return OldRecords(
      state: state,
      name: r.string('name'),
      address: r.string('address'),
      movedAt: r.dateTime('moved_at'),
      asksAt: r.dateTime('asks_at'),
      goesAt: r.dateTimeOrNull('goes_at'),
      copiedAt: r.dateTimeOrNull('copied_at'),
      rows: r.intOrNull('rows') ?? 0,
      files: r.intOrNull('files') ?? 0,
      people: r.integer('people'),
      fileLines: r.integer('file_lines'),
      fileReady: r.boolOr('file_ready', fallback: false),
    );
  }

  final OldRecordsState state;

  /// The business, where it is now and since when.
  final String name;
  final String address;
  final DateTime? movedAt;

  /// What the server calls the business, where [name] is an invented one; never shown.
  final String? realName;

  /// When the owner is asked, and when the deletion begins once they agreed.
  final DateTime? asksAt;
  final DateTime? goesAt;

  /// The last copy for the new server: its day, its records and its files.
  final DateTime? copiedAt;
  final int rows;
  final int files;

  /// How many people belong to the business on this server.
  final int people;

  /// How many lines only this server knows, and whether the owner saved them or does not need them.
  final int fileLines;
  final bool fileReady;

  /// The same under another [name] and [address], for a page that is filmed. The real name is kept for the answer of the owner.
  OldRecords shownAs({required String name, required String address}) => OldRecords(
    state: state,
    name: name,
    address: address,
    movedAt: movedAt,
    asksAt: asksAt,
    goesAt: goesAt,
    copiedAt: copiedAt,
    rows: rows,
    files: files,
    people: people,
    fileLines: fileLines,
    fileReady: fileReady,
    realName: realName ?? this.name,
  );

  /// The name to send for the [typed] one: the real one where the page showed an invented name and the owner typed that.
  String nameToSend(String typed) => realName != null && typed.trim() == name.trim() ? realName! : typed;
}

/// The file of the owner: what the old server noted after the last copy.
@immutable
class OldRecordsFile {
  const OldRecordsFile(this.bytes, {required this.lines});

  /// The answer of `business_old_records_file_v1`, its lines kept word for word and set out so that a person can read them. An answer
  /// without one of the two lists is no file: what is not in it would be deleted unread.
  factory OldRecordsFile.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'business_old_records_file_v1');
    final reads = r.requiredList('reads');
    final latePayments = r.requiredList('late_payments');
    final content = {
      'format': r.integer('format'),
      'business': r.string('business'),
      'name': r.string('name'),
      'made_at': r.string('made_at'),
      'reads': reads,
      'late_payments': latePayments,
    };
    return OldRecordsFile(utf8.encode(const JsonEncoder.withIndent('  ').convert(content)), lines: reads.length + latePayments.length);
  }

  final Uint8List bytes;

  /// How many lines it holds: the server asks for the file again when more came since.
  final int lines;

  /// What the file is called when it is saved on the day [now].
  static String fileName(DateTime now) => 'old-records-${now.toIso8601String().substring(0, 10)}.json';
}

/// The question about the old records on the server a business has left.
abstract interface class OldRecordsRepository {
  /// The address of the server without its scheme, for the page to name it where the owner agrees.
  String get serverName;

  /// What the owner of the business of [workspaceId] reads. A server from before the question refuses the call as unknown.
  Future<OldRecords> read(String workspaceId);

  /// The file of what only this server knows, with the second factor.
  Future<OldRecordsFile> file(String workspaceId);

  /// Says that the file was saved with so many [lines], or null: that it is not needed.
  Future<void> fileDone(String workspaceId, int? lines);

  /// The answer: a yes with the typed [name] of the business, or a no, which also takes a yes back.
  Future<OldRecords> answer(String workspaceId, {required bool yes, String name = ''});
}
