// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The businesses that moved away and how far their old records are, as the operator of the old server reads them: numbers and days, never
// a person. Pure.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// Why the deletion does not go on.
enum OldRecordsTroubleKind {
  /// Tables, stored secrets or file stores of a newer version, or a link to records of others: nobody has decided what happens to them.
  tables,
  secrets,
  buckets,
  keys,

  /// A file was not deleted yet.
  file,

  /// The records were in use, or a table waits for another one.
  busy,
  wait,

  /// The business is here again: its files stay.
  back,

  /// Anything else, with the code of the database.
  error,
}

/// What the server noted, as a kind and the names of tables or a code; never words of a record.
@immutable
class OldRecordsTrouble {
  const OldRecordsTrouble(this.kind, [this.what = '']);

  /// Reads `KIND` or `KIND: NAMES`. A kind this app does not know is an error with the whole note, so the operator can pass it on.
  factory OldRecordsTrouble.fromWire(String note) {
    final cut = note.indexOf(':');
    final kind = OldRecordsTroubleKind.values.asNameMap()[cut < 0 ? note : note.substring(0, cut)];
    return kind == null
        ? OldRecordsTrouble(OldRecordsTroubleKind.error, note)
        : OldRecordsTrouble(kind, cut < 0 ? '' : note.substring(cut + 1).trim());
  }

  final OldRecordsTroubleKind kind;
  final String what;
}

/// How far the old records of one business are.
enum OldRecordsStage {
  /// The owner is asked on a day to come.
  waits,

  /// The owner is asked and has not answered.
  asked,

  /// The owner agreed; the deletion begins on its day.
  agreed,

  /// The records go, piece by piece.
  records,

  /// The records are gone, files are left.
  files,

  /// Nothing is left.
  done,
}

/// One business that moved away.
@immutable
class OperatorOldRecords {
  const OperatorOldRecords({
    required this.id,
    required this.name,
    required this.address,
    required this.movedAt,
    required this.asksAt,
    this.rows,
    this.files,
    this.goesAt,
    this.beganAt,
    this.rowsGone = 0,
    this.rowsGoneAt,
    this.trouble,
    this.doneAt,
    this.backAtRest,
  });

  /// One row of `operator_old_records_v1`.
  factory OperatorOldRecords.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'operator_old_records_v1');
    final trouble = r.stringOrNull('trouble');
    return OperatorOldRecords(
      id: r.string('business'),
      name: r.string('name'),
      address: r.string('address'),
      movedAt: r.dateTime('moved_at'),
      asksAt: r.dateTime('asks_at'),
      rows: r.intOrNull('rows'),
      files: r.intOrNull('files'),
      goesAt: r.dateTimeOrNull('goes_at'),
      beganAt: r.dateTimeOrNull('began_at'),
      rowsGone: r.intOrNull('rows_gone') ?? 0,
      rowsGoneAt: r.dateTimeOrNull('rows_gone_at'),
      trouble: trouble == null ? null : OldRecordsTrouble.fromWire(trouble),
      doneAt: r.dateTimeOrNull('done_at'),
      backAtRest: r.json['back'] == null ? null : r.boolOr('back', fallback: false),
    );
  }

  final String id;
  final String name;

  /// Where it is now, since when.
  final String address;
  final DateTime movedAt;

  /// The size of the last copy; null when the server did not count it.
  final int? rows;
  final int? files;

  final DateTime asksAt;
  final DateTime? goesAt;
  final DateTime? beganAt;
  final int rowsGone;
  final DateTime? rowsGoneAt;
  final OldRecordsTrouble? trouble;
  final DateTime? doneAt;

  /// Whether it is at rest, when a restored backup brought it back here; null when it did not come back.
  final bool? backAtRest;

  /// How far it is at [now].
  OldRecordsStage stageAt(DateTime now) => switch (this) {
    OperatorOldRecords(doneAt: _?) => OldRecordsStage.done,
    OperatorOldRecords(rowsGoneAt: _?) => OldRecordsStage.files,
    OperatorOldRecords(beganAt: _?) => OldRecordsStage.records,
    OperatorOldRecords(goesAt: _?) => OldRecordsStage.agreed,
    _ => asksAt.isAfter(now) ? OldRecordsStage.waits : OldRecordsStage.asked,
  };

  /// The same with the question on another day, [at].
  OperatorOldRecords asked(DateTime at) =>
      OperatorOldRecords(id: id, name: name, address: address, movedAt: movedAt, asksAt: at, rows: rows, files: files);

  /// The same under another [name] and [address], for a page that is filmed.
  OperatorOldRecords named(String name, String address) => OperatorOldRecords(
    id: id,
    name: name,
    address: address,
    movedAt: movedAt,
    asksAt: asksAt,
    rows: rows,
    files: files,
    goesAt: goesAt,
    beganAt: beganAt,
    rowsGone: rowsGone,
    rowsGoneAt: rowsGoneAt,
    trouble: trouble,
    doneAt: doneAt,
  );
}
