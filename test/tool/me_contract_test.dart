// SPDX-License-Identifier: AGPL-3.0-or-later
//
// contracts/me/operations.txt, everything made from it, the database behind it and the apps in front of it agree.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/me_contract/parse.dart';
import '../../tool/me_contract/released.dart';
import '../../tool/me_contract/render.dart';

/// The arguments of every definition in a snapshot, each true when it may be left out.
List<Map<String, bool>> signaturesOf(String sql) => [
  for (final m in RegExp(r'^CREATE OR REPLACE FUNCTION public\.\w+\(', multiLine: true).allMatches(sql))
    {
      for (final a in _arguments(sql, m.end))
        if (RegExp(r'^(?:VARIADIC )?"?(\w+)"? ').firstMatch(a) case final name?) name[1]!: a.contains(' DEFAULT '),
    },
];

/// The texts between the commas of a list that starts at [i], up to its closing bracket.
List<String> _arguments(String sql, int i) {
  final out = <String>[];
  var depth = 0, quoted = false, start = i;
  for (; ; i++) {
    final c = sql[i];
    if (c == "'") quoted = !quoted;
    if (quoted) continue;
    if (depth == 0 && (c == ',' || c == ')')) {
      final text = sql.substring(start, i).trim();
      if (text != '' && !text.startsWith('OUT ')) out.add(text);
      start = i + 1;
      if (c == ')') return out;
    }
    if (c == '(' || c == '[') depth++;
    if (c == ')' || c == ']') depth--;
  }
}

void main() {
  final contract = parseMeContract(File(meContractPaths.source).readAsStringSync());

  test('the files made from the contract are up to date: dart run tool/build_me_contract.dart', () {
    for (final MapEntry(key: path, value: text) in renderMeContract(contract).entries) {
      expect(File(path).readAsStringSync(), text, reason: path);
    }
  });

  test('the newest migration that names the operations of certified apps names these: dart run tool/build_me_contract.dart --sql', () {
    const from = '-- BEGIN ME OPERATIONS', to = '-- END ME OPERATIONS\n';
    final named = [
      for (final f in Directory('supabase/migrations').listSync().whereType<File>())
        if (f.path.endsWith('.sql') && f.readAsStringSync().contains(from)) f,
    ]..sort((a, b) => a.path.compareTo(b.path));
    if (contract.values.every((o) => o['scope'] == null)) return; // until certified apps are built in
    final sql = named.last.readAsStringSync();
    expect(sql.substring(sql.indexOf(from), sql.indexOf(to) + to.length), renderSqlBlock(contract), reason: named.last.path);
  });

  test('the database has every function the contract calls, with these arguments and no other that must be given', () {
    for (final op in contract.values) {
      final own = op['own'] as Map<String, Object?>?, rpc = own?['rpc'];
      if (rpc == null) continue;
      final args = own!['args'] as Map<String, String?>? ?? const {};
      final fits = signaturesOf(File('supabase/schema/functions/$rpc.sql').readAsStringSync()).any(
        (s) => args.keys.every(s.containsKey) && s.entries.every((p) => p.value || (args.containsKey(p.key) && !(args[p.key]?.endsWith('?') ?? false))),
      );
      expect(fits, isTrue, reason: '${op['id']}: $rpc does not take (${args.keys.join(', ')})');
      for (final from in args.values.nonNulls) {
        final field = from.split('.').first.replaceAll('?', '');
        expect(field == r'$key' || field == 'cursor' || (op['input']! as Map).containsKey(field), isTrue, reason: '${op['id']} has no field $field');
      }
    }
  });

  test('what a released app asks is still answered', () {
    for (final f in Directory('contracts/consumer/releases').listSync().whereType<File>()) {
      final me = (jsonDecode(f.readAsStringSync()) as Map)['me'];
      if (me is Map<String, Object?>) expect(brokenForReleased(me, contract), isEmpty, reason: f.path);
    }
    // and a change that breaks one is found
    final was = releasedMeOperations(contract);
    expect(brokenForReleased(was, contract), isEmpty);
    expect(brokenForReleased({...was, 'old.thing': {'at': 'GET /v1/old', 'fields': <String, Object?>{}}}, contract), ['old.thing is gone']);
    expect(brokenForReleased({'meetings.get': {'at': 'GET /v1/meeting', 'fields': {'who': {'type': 'uuid'}}}}, contract), [
      'meetings.get has another address',
      'meetings.get does not know who any more',
      'meetings.get needs id now',
    ]);
    const title = {'type': 'text', 'maxLength': 300, 'required': true};
    expect(brokenForReleased({'meetings.create': {'at': 'POST /v1/meetings', 'fields': {'title': title}}}, contract), [
      'meetings.create takes less in title than before',
      'meetings.create needs starts_at now',
      'meetings.create needs ends_at now',
    ]);
  });
}
