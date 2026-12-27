// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a joined read asks of the server, and whether the server can answer it.
//
// A read that embeds another table (`select('*, orders(...)')`) leaves the
// choice of the relation between the two tables to the server. With two
// relations between them it refuses the whole read (PGRST201), so the read has
// to name one: `orders!<foreign key>(...)`. Two parts live here: the
// relations as the contract states them, and the select string taken apart. The
// reads themselves are found by source_reads.dart.

/// One foreign key of the contract: [table]'s [columns] point at [target].
typedef ForeignKey = ({String name, String table, List<String> columns, String target});

/// One way from a table to [other]: the foreign key or the junction table it
/// goes over, and the [names] a read may choose it by.
typedef TableRelation = ({String other, Set<String> names, bool outward});

/// The foreign keys and primary keys of the public schema, and the relations
/// the server derives from them.
class ContractRelations {
  ContractRelations._(this._foreignKeys, this._primaryKeys);

  /// Reads the constraint lines of [contract] (assets/instance/contract.txt).
  /// A line that states a key and cannot be read stops the reading: a relation
  /// that is left out would let an ambiguous read pass.
  factory ContractRelations.fromContract(String contract) {
    final foreign = <ForeignKey>[];
    final primary = <String, Set<String>>{};
    for (final line in contract.split('\n')) {
      if (!line.startsWith('constraint ')) continue;
      final states = line.contains(RegExp(r'^constraint \S+ (FOREIGN|PRIMARY) KEY'));
      if (!states) continue;
      final key = _key.firstMatch(line);
      if (key == null) throw FormatException('a key of the contract cannot be read', line);
      final columns = _names(key.group(4)!);
      if (key.group(3) == 'PRIMARY') {
        primary[key.group(1)!] = columns.toSet();
      } else {
        final target = key.group(5);
        if (target == null) throw FormatException('a foreign key without a target', line);
        foreign.add((name: key.group(2)!, table: key.group(1)!, columns: columns, target: target));
      }
    }
    return ContractRelations._(foreign, primary);
  }

  static final _key = RegExp(
    r'^constraint ([a-z0-9_]+)\.(\S+) (FOREIGN|PRIMARY) KEY \(([^)]*)\)(?: REFERENCES ([a-z0-9_.]+)\()?',
  );

  static List<String> _names(String list) => [for (final n in list.split(',')) n.trim()];

  final List<ForeignKey> _foreignKeys;
  final Map<String, Set<String>> _primaryKeys;

  /// Every relation that starts at [table], as the server sees them: its own
  /// foreign keys, the foreign keys that point at it, and the way through a
  /// junction, a table whose primary key holds a foreign key to each side.
  ///
  /// A foreign key of a table to itself is one relation here: the server takes
  /// the children when only the table is named, and does not refuse.
  late final Map<String, List<TableRelation>> _from = _relations();

  Map<String, List<TableRelation>> _relations() {
    final from = <String, List<TableRelation>>{};
    void add(String table, TableRelation relation) => (from[table] ??= []).add(relation);
    for (final key in _foreignKeys) {
      final names = {key.name, if (key.columns.length == 1) key.columns.single};
      add(key.table, (other: key.target, names: names, outward: true));
      if (key.table != key.target) add(key.target, (other: key.table, names: names, outward: false));
    }
    final byTable = <String, List<ForeignKey>>{};
    for (final key in _foreignKeys) {
      (byTable[key.table] ??= []).add(key);
    }
    for (final MapEntry(key: junction, value: keys) in byTable.entries) {
      final primary = _primaryKeys[junction] ?? const <String>{};
      final inPrimary = [for (final k in keys) if (primary.containsAll(k.columns)) k];
      for (final here in inPrimary) {
        for (final there in inPrimary) {
          if (here == there) continue;
          add(here.target, (other: there.target, names: {junction}, outward: false));
        }
      }
    }
    return from;
  }

  /// The relations the server finds for [join] in a read of [origin]. One is an
  /// answer, none and several are refusals.
  List<TableRelation> found(String origin, JoinedTable join) => [
    for (final r in _from[origin] ?? const <TableRelation>[])
      if (join.name case final name?)
        if (r.other == join.table && r.names.contains(name)) r else ...const <TableRelation>[]
      // Without a name the table may be written as the foreign key or its
      // column instead ("client_id(...)"), which names the relation too.
      else if (r.other == join.table || (r.outward && r.names.contains(join.table)))
        r,
  ];

  /// The names that choose exactly one relation between [origin] and [other].
  List<String> choices(String origin, String other) {
    final between = [for (final r in _from[origin] ?? const <TableRelation>[]) if (r.other == other) r];
    final names = {for (final r in between) ...r.names};
    return [for (final n in names) if (between.where((r) => r.names.contains(n)).length == 1) n]..sort();
  }

  /// What is wrong with the joined tables of [select] in a read of [table], one
  /// sentence each, the tables inside a joined one included. Throws a
  /// [FormatException] for a select that cannot be read.
  List<String> refusals(String table, String select) => _refused(table, joinedTables(select));

  List<String> _refused(String origin, List<JoinedTable> joins) {
    final refusals = <String>[];
    for (final join in joins) {
      final relations = found(origin, join);
      if (relations.length == 1) {
        refusals.addAll(_refused(relations.single.other, join.inside));
        continue;
      }
      final other = join.table;
      final names = choices(origin, other);
      final offer = names.isEmpty ? 'the contract states no name for this pair' : [for (final n in names) '$other!$n'].join(', ');
      final sentence = switch (join.name) {
        final name? when relations.isEmpty => '$origin and $other: "$name" is no relation of the two; name one of: $offer',
        _ when relations.isEmpty => '$origin and $other: the contract holds no relation between the two',
        _ => '$origin and $other: ${relations.length} relations and none chosen; name one of: $offer',
      };
      // What the joined table holds is read all the same: one run names all
      // that is wrong with a read.
      refusals
        ..add(sentence)
        ..addAll(_refused(other, join.inside));
    }
    return refusals;
  }
}

/// One table a select string embeds, with what is embedded [inside] it.
class JoinedTable {
  JoinedTable({required this.table, this.alias, this.name, this.inside = const []});

  /// The table, or the foreign key or column written in its place.
  final String table;

  /// The word before the colon, or null.
  final String? alias;

  /// The relation chosen after the exclamation mark, or null.
  final String? name;

  final List<JoinedTable> inside;

  /// The key of the joined rows in the answer, and the word a filter on them
  /// starts with: the alias, else the table. The chosen relation is no part of it.
  String get key => alias ?? table;
}

final _embed = RegExp(r'^(?:\.\.\.)?(?:([A-Za-z_]\w*):)?([A-Za-z_]\w*)((?:!\w+)*)\((.*)\)$');
final _aggregate = RegExp(r'^(?:\w+:)?(?:[\w>-]+(?:::\w+)?\.(?:sum|avg|min|max|count)|count)\(\)(?:::\w+)?$');
final _column = RegExp(r'^(?:\w+:)?(?:\*|\w+(?:->>?\w+)*)(?:::\w+)?$');

/// The tables [select] embeds. Throws a [FormatException] for a part that is
/// neither a column nor an embedded table, so nothing passes unread.
List<JoinedTable> joinedTables(String select) {
  final joins = <JoinedTable>[];
  final text = select.replaceAll(RegExp(r'\s+'), '');
  if (text.isEmpty) return joins;
  for (final part in _parts(text)) {
    if (_column.hasMatch(part) || _aggregate.hasMatch(part)) continue;
    final match = _embed.firstMatch(part);
    if (match == null) throw FormatException('"$part" is neither a column nor a joined table');
    // "inner" and "left" say how to join; any other word chooses the relation.
    final names = match.group(3)!.split('!').where((w) => w.isNotEmpty && w != 'inner' && w != 'left').toList();
    if (names.length > 1) throw FormatException('"$part" names more than one relation');
    joins.add(JoinedTable(
      table: match.group(2)!,
      alias: match.group(1),
      name: names.firstOrNull,
      inside: joinedTables(match.group(4)!),
    ));
  }
  return joins;
}

/// [text] cut at the commas outside every bracket.
List<String> _parts(String text) {
  final parts = <String>[];
  var depth = 0;
  var start = 0;
  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    if (char == '(') depth++;
    if (char == ')') depth--;
    if (depth < 0) throw FormatException('a bracket closes that never opened: "$text"');
    if (char == ',' && depth == 0) {
      parts.add(text.substring(start, i));
      start = i + 1;
    }
  }
  if (depth != 0) throw FormatException('a bracket stays open: "$text"');
  return parts..add(text.substring(start));
}
