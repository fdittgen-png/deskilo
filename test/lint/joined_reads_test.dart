// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every joined read of the app is one the server can answer. Between two tables
// with more than one relation the server does not choose: it refuses the whole
// read (PGRST201), and a page that takes the refusal for an empty list shows
// nothing. The relations are the contract's, so a migration that adds a second
// one turns the reads red that have to name it.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/features/money/domain/service_activity.dart';
import 'package:flutter_test/flutter_test.dart';

import 'joined_reads.dart';
import 'lint_sources.dart';
import 'source_reads.dart';

/// What is wrong with the joined reads of [reads], as "file:line: sentence". A
/// read whose table or select string the syntax does not show is one of them,
/// except a select that comes from the operations of the public network
/// ([_fromOperations]): those are read from their own list.
List<String> _problems(SourceReads reads, ContractRelations relations) {
  final problems = <String>[];
  for (final read in reads.all()) {
    final selects = read.selects;
    if (selects == null) {
      if (!read.written.endsWith(_fromOperations)) {
        problems.add('${read.place}: this read cannot be understood: ${read.written}');
      }
      continue;
    }
    final joined = selects.where((s) => s.contains('('));
    if (joined.isEmpty) continue;
    final tables = read.tables;
    if (tables == null) {
      problems.add('${read.place}: the table this read starts from cannot be understood: ${read.written}');
      continue;
    }
    final sentences = <String>{};
    for (final table in tables) {
      for (final select in joined) {
        try {
          sentences.addAll(relations.refusals(table, select));
        } on FormatException catch (e) {
          sentences.add('this read cannot be understood: ${e.message}');
        }
      }
    }
    problems.addAll([for (final s in sentences) '${read.place}: $s']);
  }
  return problems;
}

/// How a read spells the columns an operation of the public network lists.
const _fromOperations = '.selectClause';

/// A contract in small: a period has two relations to its plan, one to its
/// member; a badge is held by members through a junction.
const _contract = '''
constraint periods.periods_pkey PRIMARY KEY (id)
constraint periods.periods_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES plans(id) ON DELETE CASCADE
constraint periods.periods_plan_id_same_workspace FOREIGN KEY (workspace_id, plan_id) REFERENCES plans(workspace_id, id) ON DELETE CASCADE
constraint periods.periods_member_id_fkey FOREIGN KEY (member_id) REFERENCES members(id)
constraint members.members_boss_id_fkey FOREIGN KEY (boss_id) REFERENCES members(id)
constraint plans.plans_owner_id_fkey FOREIGN KEY (owner_id) REFERENCES members(id)
constraint plans.plans_payer_id_fkey FOREIGN KEY (payer_id) REFERENCES members(id)
constraint holders.holders_pkey PRIMARY KEY (badge_id, member_id)
constraint holders.holders_badge_id_fkey FOREIGN KEY (badge_id) REFERENCES badges(id)
constraint holders.holders_member_id_fkey FOREIGN KEY (member_id) REFERENCES members(id)
constraint badges.badges_maker_id_fkey FOREIGN KEY (maker_id) REFERENCES members(id)
''';

/// The problems of one planted file, without the file's name.
List<String> _planted(String code, {Map<String, String> beside = const {}}) => [
  for (final p in _problems(
    SourceReads({'a.dart': "import 'package:supabase_flutter/supabase_flutter.dart';\n$code", ...beside}),
    ContractRelations.fromContract(_contract),
  ))
    p.replaceFirst('a.dart:', ''),
];

void main() {
  final contract = File('assets/instance/contract.txt').readAsStringSync();

  test('every joined read in lib/ names its relation where the server has a choice', () {
    final reads = SourceReads({
      for (final f in handWrittenDartFiles('lib')) f.path.replaceAll(r'\', '/'): f.readAsStringSync(),
    }, known: {
      // One column for each rule an activity can have, listed by the enum.
      'lib/features/money/data/supabase_service_category_repository.dart:_activity':
          ['variant', 'words', for (final rule in ActivityRule.values) rule.column].join(', '),
    });
    expect(
      reads.all().where((r) => r.selects?.any((s) => s.contains('(')) ?? false),
      isNotEmpty,
      reason: 'the walk finds the joined reads',
    );
    expect(
      _problems(reads, ContractRelations.fromContract(contract)),
      isEmpty,
      reason:
          'Write the relation after the table: table!name(...). Where both carry the same rows, take the one '
          'that carries the business as well. A read that cannot be understood gets its table and its columns as '
          'texts or constants this rule can follow.',
    );
  });

  test('the operations of the public network join nothing the server refuses', () {
    final relations = ContractRelations.fromContract(contract);
    final file = jsonDecode(File('contracts/public_network/operations.json').readAsStringSync()) as Map<String, Object?>;
    final read = <String>[];
    final problems = <String>[];
    void walk(Object? node) {
      if (node case {'relation': final String table, 'select': final List<Object?> columns}) {
        read.add(table);
        problems.addAll(relations.refusals(table, columns.join(',')));
      }
      if (node is Map) node.values.forEach(walk);
      if (node is List) node.forEach(walk);
    }

    walk(file);
    expect(read, isNotEmpty, reason: 'the operations that read a table are found');
    expect(problems, isEmpty);
  });

  test('the read of the planned expenses as it was is red, and says what to write', () {
    final problems = _problems(
      SourceReads({
        'lib/old.dart': '''
import 'package:supabase_flutter/supabase_flutter.dart';
Future<void> read(SupabaseClient c) => c.from('expense_occurrences')
    .select('*, expense_schedules!inner(title, amount_cents, origin)')
    .eq('expense_schedules.origin', 'member_outlay');
''',
      }),
      ContractRelations.fromContract(contract),
    );
    expect(problems, [
      'lib/old.dart:3: expense_occurrences and expense_schedules: 2 relations and none chosen; name one of: '
          'expense_schedules!expense_occurrences_schedule_id_fkey, '
          'expense_schedules!expense_occurrences_schedule_id_same_workspace, '
          'expense_schedules!schedule_id',
    ]);
  });

  test('more than one relation and no name is red, however the read is written', () {
    const two = 'periods and plans: 2 relations and none chosen; name one of: '
        'plans!periods_plan_id_fkey, plans!periods_plan_id_same_workspace, plans!plan_id';
    for (final select in [
      "'*, plans(title)'",
      "'*, plans!inner(title)'",
      "'*, plans!left(title)'",
      "'*, p:plans!inner(title)'",
      "'id, '\n 'plans(title, '\n 'cents)'",
    ]) {
      expect(_planted("final r = c.from('periods').select($select);"), ['2: $two'], reason: select);
    }
    expect(_planted("final r = c.from('plans').select('*, periods(id)');").single, contains('plans and periods: 2 relations'),
        reason: 'the other direction');
    expect(_planted("final r = c.from('periods').select('id, plans!plan_id(members(name))');").single,
        contains('plans and members: 2 relations'), reason: 'a table inside a joined one');
    expect(_planted("final r = c.from('members').select('periods(plans(title))');"), ['2: $two']);
    expect(_planted("final r = c.from('badges').select('members(name)');").single, contains('badges and members: 2 relations'),
        reason: 'a foreign key beside the way through a junction');
  });

  test('a name chooses, and only a name of the pair', () {
    for (final select in [
      '*, plans!periods_plan_id_same_workspace!inner(title)',
      '*, plans!inner!periods_plan_id_fkey(title)',
      'p:plans!plan_id(title), members(name)',
      'plan_id(title)',
      'plans!plan_id(owner:members!plans_owner_id_fkey(name), payer:members!payer_id(name))',
    ]) {
      expect(_planted("final r = c.from('periods').select('$select');"), isEmpty, reason: select);
    }
    expect(_planted("final r = c.from('badges').select('members!holders(name), maker:members!maker_id(name)');"), isEmpty);
    expect(_planted("final r = c.from('members').select('id, members(name)');"), isEmpty,
        reason: 'a table joined to itself by one foreign key is answered with its children');
    expect(_planted("final r = c.from('periods').select('plans!periods_member_id_fkey(title)');").single,
        contains('"periods_member_id_fkey" is no relation of the two; name one of: plans!periods_plan_id_fkey'));
    expect(_planted("final r = c.from('periods').select('badges(id)');").single, contains('holds no relation between the two'));
  });

  test('constants, parameters and closures are followed to the text that is sent', () {
    const red = 'periods and plans: 2 relations';
    expect(_planted("const _t = 'periods'; const _c = 'id, \$_p(title)'; const _p = 'plans';\nfinal r = c.from(_t).select(_c);").single,
        startsWith('3: $red'));
    expect(
      _planted("final r = c.from(Names.periods).select('\${Names.plans}!inner(title)');",
          beside: {'names.dart': "abstract final class Names { static const periods = 'periods', plans = 'plans'; }"}).single,
      contains(red),
    );
    expect(_planted("""
Future<void> _rows(String columns) => c.from('periods').select(columns);
void read() { _rows('id'); _rows('id, plans(title)'); }""").single, contains(red));
    expect(_planted("""
Future<void> _with(Future<void> Function(String more) read) async { await read(''); await read(', plans(title)'); }
void read() => _with((more) => c.from('periods').select('id\$more'));""").single, contains(red));
    expect(_planted("void read() { final q = c.from('periods'); q.select('plans(title)'); }").single, contains(red));
    expect(_planted("final r = c.from('periods').insert({}).select('plans(title)').single();").single, contains(red));
  });

  test('a read that cannot be understood is reported, never passed over', () {
    for (final code in [
      "void read(String columns) => c.from('periods').select(columns);",
      "void read(String table) => c.from(table).select('id, plans(title)');",
      "void read() => c.rpc('periods_of').select('id, plans(title)');",
      "void read() { var columns = 'id'; c.from('periods').select(columns); }",
      "void _read(String columns) => c.from('periods').select(columns);\nfinal handedOn = _read;",
      "void read() => c.from('periods').select('id, plans(title');",
      "void read() => c.from('periods').select('id, plans!a!b(title)');",
      "void read() => c.from('periods').select('id, pl-ans(title)');",
      "void read() { final q = q.select(columns); }",
    ]) {
      expect(_planted(code).single, contains('cannot be understood'), reason: code);
    }
    expect(_planted('final p = ref.watch(provider.select((s) => s.name));'), isEmpty, reason: 'no read of the server');
    expect(_planted("final r = c.from('periods').select('id, plans!plan_id(), cents.sum(), n:count(), a::text, b->>c');"), isEmpty);
    expect(() => ContractRelations.fromContract('constraint a.b FOREIGN KEY nonsense'), throwsFormatException);
  });
}
