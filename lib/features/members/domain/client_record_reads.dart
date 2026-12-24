// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who read a client's record, and the export of a record for its client, as the server answers them. The list carries
// people, times and grounds, never what a record says. A word a newer server sends reads as unknown. Pure Dart.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// What the list of reads is asked by: the client whose record was read, or the person who read.
enum ClientRecordReadsBy { client, reader }

/// What a person opened, or handed out.
enum ClientRecordReadKind {
  /// One record with its notes.
  record,

  /// The list of a client's records.
  records,

  /// A client's consents.
  consents,

  /// The export made for the client.
  export,

  /// A kind this app does not know.
  unknown;

  /// The kind the server's word [raw] stands for.
  static ClientRecordReadKind fromWire(String? raw) => switch (raw) {
    'record' => record,
    'records' => records,
    'consents' => consents,
    'export' => export,
    _ => unknown,
  };
}

/// The ground on which the record was open to the reader.
enum ClientRecordGround {
  administrator('administrator'),
  author('author'),
  assignment('assignment'),
  appointmentUpcoming('appointment_upcoming'),
  appointmentWindow('appointment_window'),
  consentStaff('consent_staff'),
  subject('subject'),

  /// A ground this app does not know.
  unknown('');

  const ClientRecordGround(this.wire);

  /// The server's word.
  final String wire;

  /// The ground the server's word [raw] stands for.
  static ClientRecordGround fromWire(String? raw) =>
      values.firstWhere((g) => g != unknown && g.wire == raw, orElse: () => unknown);
}

/// One read of a client's record: who, of whom, when, on what ground and how much. It has no content.
class ClientRecordRead {
  const ClientRecordRead({
    required this.id,
    required this.readAt,
    required this.memberId,
    required this.readerMemberId,
    required this.readerName,
    required this.ground,
    required this.kind,
    required this.revisions,
  });

  /// The read in a row of the server's answer.
  factory ClientRecordRead.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'client_record_reads_v1.items');
    return ClientRecordRead(
      id: r.string('id'),
      readAt: r.dateTime('read_at'),
      memberId: r.string('member_id'),
      readerMemberId: r.string('reader_member_id'),
      readerName: r.stringOrNull('reader_name'),
      ground: ClientRecordGround.fromWire(r.stringOrNull('reach')),
      kind: ClientRecordReadKind.fromWire(r.stringOrNull('read_kind')),
      revisions: r.list('revision_ids').length,
    );
  }

  final String id;
  final DateTime readAt;

  /// The client whose record was read.
  final String memberId;
  final String readerMemberId;

  /// Null once the reader's account carries no name.
  final String? readerName;
  final ClientRecordGround ground;
  final ClientRecordReadKind kind;

  /// How many revisions of notes the reader was shown.
  final int revisions;

  /// The same read with another [name] for its reader.
  ClientRecordRead withReaderName(String name) => ClientRecordRead(
    id: id,
    readAt: readAt,
    memberId: memberId,
    readerMemberId: readerMemberId,
    readerName: name,
    ground: ground,
    kind: kind,
    revisions: revisions,
  );
}

/// One page of the list of reads, newest first.
class ClientRecordReadsPage {
  const ClientRecordReadsPage({required this.items, required this.next});

  /// The page in the server's answer.
  factory ClientRecordReadsPage.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'client_record_reads_v1');
    return ClientRecordReadsPage(
      items: [for (final i in r.requiredList('items')) ClientRecordRead.fromJson(i)],
      next: json is Map ? json['next'] as Object? : null,
    );
  }

  final List<ClientRecordRead> items;

  /// The key of the next page, passed on as the server gave it: a time read and written again could lose its last
  /// digits, and with them reads of nearly the same time. Null when this page is the last.
  final Object? next;
}

/// The export of a client's record, made for the client.
class ClientRecordExport {
  const ClientRecordExport._(this._answer);

  /// The export in the server's [json]. An answer without one of its parts is refused: a file that lacks a part would
  /// read as if there were nothing of it.
  factory ClientRecordExport.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'client_record_export_v1')
      ..string('id')
      ..dateTime('exported_at');
    for (final part in const ['records', 'notes', 'consents', 'assignments', 'left_out']) {
      r.requiredList(part);
    }
    return ClientRecordExport._({
      for (final MapEntry(:key, :value) in (json! as Map).entries)
        // whether the request was sent twice is of no use to the client, and would make two files of one export
        if (key != 'replayed') '$key': value,
    });
  }

  final Map<String, Object?> _answer;

  /// The export's id: the same for a request sent again.
  String get id => _answer['id']! as String;

  /// The file: the server's answer as readable JSON, with what is left out in the server's words.
  Uint8List bytes() => Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert(_answer)));

  /// The file's name on the day [now]: it names neither the client nor the reason.
  static String fileName(DateTime now) => 'deskilo-client-record-${now.toIso8601String().substring(0, 10)}.json';
}
