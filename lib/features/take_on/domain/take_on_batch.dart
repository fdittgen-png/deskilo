// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'take_on_kind.dart';

/// How far the server is with a file.
enum TakeOnState {
  /// Kept and perhaps checked; nothing of it is written.
  staged,

  /// Some of its lines are written, others still wait.
  applying,

  /// Every accepted line is written.
  applied,

  /// Some of what it wrote is taken back, the rest still stands.
  undoing,

  /// What it wrote is taken back.
  undone,

  /// A state this build does not know.
  unknown;

  /// Whether the file is or is being taken back. It goes on only when a person brings it again.
  bool get isTakenBack => this == undoing || this == undone;
}

/// What the server says about one line.
enum TakeOnVerdict {
  /// It can be added, or was.
  accepted,

  /// It is not added; the line says why.
  refused,

  /// Its key was brought before: the record is there.
  known,

  /// A verdict this build does not know.
  unknown,
}

/// The lines of a file by verdict.
class TakeOnCounts {
  /// The counts as the server gives them.
  const TakeOnCounts({required this.rows, this.accepted = 0, this.refused = 0, this.known = 0});

  /// All lines.
  final int rows;

  /// The lines that can be added or were.
  final int accepted;

  /// The lines that are not added.
  final int refused;

  /// The lines whose record was there before.
  final int known;

  /// The lines without a verdict.
  int get open => rows - accepted - refused - known;

  @override
  bool operator ==(Object other) =>
      other is TakeOnCounts &&
      (other.rows, other.accepted, other.refused, other.known) == (rows, accepted, refused, known);

  @override
  int get hashCode => Object.hash(rows, accepted, refused, known);

  @override
  String toString() => '$rows lines: $accepted accepted, $refused refused, $known known';
}

/// A file the business brought, as it stands in the list of its files.
class TakeOnBatch {
  /// The file under its [id].
  const TakeOnBatch({
    required this.id,
    required this.kind,
    required this.fileName,
    required this.state,
    required this.counts,
    required this.broughtAt,
    this.emptiedAt,
    this.waiting,
  });

  /// The id the server knows the file by.
  final String id;

  /// What its lines are, or null for a kind this build does not know.
  final TakeOnKind? kind;

  /// The name of the file.
  final String fileName;

  /// How far the server is with it.
  final TakeOnState state;

  /// Its lines by verdict, at the last answer.
  final TakeOnCounts counts;

  /// When it was brought, the last time its lines were taken in.
  final DateTime broughtAt;

  /// When the values of its lines were emptied, or null while they are kept.
  final DateTime? emptiedAt;

  /// The accepted lines that are not written yet, or null when it was not asked: only a file whose adding or taking back
  /// stopped is asked, and the question may have failed.
  final int? waiting;
}

/// The accepted lines of a file of items that have no price and so come in as not for sale: how many, and up to three of
/// them by name.
typedef TakeOnNotForSale = ({int count, List<String> names});

/// The answer of every call about a file: where the server stands with it.
class TakeOnStanding {
  /// The answer about the file [batchId].
  const TakeOnStanding({
    required this.batchId,
    required this.kind,
    required this.fileName,
    required this.state,
    required this.counts,
    required this.left,
    required this.toWrite,
    required this.written,
    this.replayed = false,
    this.notForSale = (count: 0, names: const []),
  });

  /// What the list of files says of [batch]: every accepted line of a file nothing is written of still waits, and of one
  /// whose adding or taking back stopped as many as were counted. How many are written is not in the list.
  TakeOnStanding.ofBatch(TakeOnBatch batch)
    : this(
        batchId: batch.id,
        kind: batch.kind,
        fileName: batch.fileName,
        state: batch.state,
        counts: batch.counts,
        left: batch.counts.open,
        toWrite: batch.waiting ?? (batch.state == TakeOnState.staged ? batch.counts.accepted : 0),
        written: null,
      );

  /// The id of the file.
  final String batchId;

  /// What its lines are, or null for a kind this build does not know.
  final TakeOnKind? kind;

  /// The name of the file.
  final String fileName;

  /// How far the server is with it.
  final TakeOnState state;

  /// Its lines by verdict.
  final TakeOnCounts counts;

  /// The lines that are not checked yet.
  final int left;

  /// The accepted lines that are not written yet.
  final int toWrite;

  /// The lines whose record stands, or null when only the list was read.
  final int? written;

  /// Whether this answers a request that was answered before.
  final bool replayed;

  /// The accepted lines without a price; none for another kind, and while only the list was read.
  final TakeOnNotForSale notForSale;
}

/// Why the server does not add a line. Worded by [field] and [reason], and by [code] where the refusal is the one of
/// the writer the line met; [message] is for the trace.
class TakeOnLineRefusal {
  /// The refusal as it is kept at the line.
  const TakeOnLineRefusal({required this.code, this.field, this.reason, this.otherLine, this.message});

  /// The code of the refusal.
  final String code;

  /// The column that is wrong, when one is named.
  final String? field;

  /// What is wrong with it.
  final String? reason;

  /// The line that has the same value already.
  final int? otherLine;

  /// The server's own words, never shown.
  final String? message;
}

/// What a record that is there already has in common with a line.
enum TakeOnAlike {
  /// The same name.
  name,

  /// The same e-mail address.
  email,

  /// Something this build does not know.
  unknown,
}

/// A record a line resembles. It is a remark: nothing is merged.
typedef TakeOnRemark = ({TakeOnAlike alike, String recordId});

/// One line of a file as the server keeps it.
class TakeOnRow {
  /// The [line] with what is known about it.
  const TakeOnRow({
    required this.line,
    required this.key,
    this.values,
    this.verdict,
    this.refusal,
    this.remarks = const [],
    this.recordId,
    this.appliedAt,
  });

  /// The row in the person's own table.
  final int line;

  /// The key as it is kept. A line of stock is known by its item and its place together: see [keyValues].
  final String key;

  /// The values by the machine name of their column, or null once they are emptied.
  final Map<String, String>? values;

  /// What the server says about it, or null while it is not checked.
  final TakeOnVerdict? verdict;

  /// Why it is refused.
  final TakeOnLineRefusal? refusal;

  /// The records it resembles.
  final List<TakeOnRemark> remarks;

  /// The record made of it, or the one that was there before.
  final String? recordId;

  /// When its record was written.
  final DateTime? appliedAt;

  /// The columns the key alone still tells once the values are emptied.
  Map<String, String> keyValues(TakeOnKind kind) => takeOnKeyValues(kind, key);

  /// What the line calls the record of [kind]: the company of a customer or else the person, the name of a supplier or an
  /// item. Empty for stock, whose lines are known by their key, and once the values are emptied.
  String nameIn(TakeOnKind kind) => switch (kind) {
    TakeOnKind.customers when _value('company').isNotEmpty => _value('company'),
    TakeOnKind.customers => '${_value('first_name')} ${_value('last_name')}'.trim(),
    TakeOnKind.suppliers || TakeOnKind.items => _value('name'),
    TakeOnKind.stock => '',
  };

  String _value(String column) => (values?[column] ?? '').trim();

  /// The key of a line of stock: its [item] and its [place] together, as the server writes it.
  static String stockKey(String item, String place) => '["${_escaped(item)}", "${_escaped(place)}"]';

  static String _escaped(String text) {
    final quoted = jsonEncode(text);
    return quoted.substring(1, quoted.length - 1);
  }
}

/// Some lines of a file, in the order of the table.
class TakeOnPage {
  /// The [rows], and whether [more] follow.
  const TakeOnPage(this.rows, {required this.more});

  /// The lines.
  final List<TakeOnRow> rows;

  /// Whether lines follow after the last one here.
  final bool more;
}

/// What the kept [key] of a line of [kind] says, by the machine name of its column: a line of stock is known by its item
/// and its place together.
Map<String, String> takeOnKeyValues(TakeOnKind kind, String key) {
  if (kind != TakeOnKind.stock || !key.startsWith('[')) return {if (key.isNotEmpty) kind.keyColumn: key};
  final parts = [for (final part in jsonDecode(key) as List<Object?>) '$part'];
  return {'item': parts.first, if (parts.length > 1 && parts[1].isNotEmpty) 'place': parts[1]};
}
