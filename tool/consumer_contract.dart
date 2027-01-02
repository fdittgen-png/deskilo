// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3731 (K4) — the consumer contract of an app: what it calls on its
// installation, extracted from its source (tool/consumer_contract/extract.dart).
//
//   dart run tool/consumer_contract.dart                 # print a summary
//   dart run tool/consumer_contract.dart --write FILE    # write the contract
//   dart run tool/consumer_contract.dart --root DIR --source TAG --write FILE
//                                                        # a release's tree
//   … --not-given LINES                                  # with the names the
//                       release's own server does not give, as printed by
//                       scripts/consumer_contract_check.sh --not-given
//
// The release contracts live in contracts/consumer/releases/<tag>.json, each
// extracted from the tree of its tag. The database job checks every one of
// them against the schema after all migrations
// (scripts/consumer_contract_check.sh): a function the release calls still
// exists and accepts the parameters it sends, and a column it reads or writes
// is still there. A name an answer is read by still stands in the text of its
// function.
//
// What the app asks of the service me-api stands under "me", from the first release that has the contract
// (contracts/me/operations.txt); test/tool/me_contract_test.dart checks that it is still answered.
//
// The kinds of value of the answers that must not go wrong go along as
// "answer_kinds": the notes of the tree (tool/consumer_answers.dart), or for a
// tag from before the notes those its contract has already.
import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';

import 'consumer_contract/answer_releases.dart';
import 'consumer_contract/answers.dart';
import 'consumer_contract/extract.dart';
import 'consumer_contract/source_tree.dart';
import 'me_contract/parse.dart';
import 'me_contract/released.dart';

/// Extracts the contract of the tree at [root]: every Dart file under `lib/`
/// and `packages/*/lib/`, generated files included. With [answers] it also
/// follows every answer to the names it is read by.
ConsumerContract extractTree(String root, {bool answers = false}) {
  final contract = ConsumerContract();
  final tree = SourceTree((path) => File('$root/$path').readAsStringSync());
  final names = File('$root/lib/core/data/server_names.dart');
  final shared = SharedNames(names.existsSync() ? names.readAsStringSync() : '');
  final migrations = Directory('$root/supabase/migrations');
  final server = ServerNames.fromMigrations(
    migrations.existsSync()
        ? migrations
              .listSync()
              .whereType<File>()
              .where((f) => f.path.endsWith('.sql'))
              .map((f) => f.readAsStringSync())
        : const [],
  );
  final dirs = [
    Directory('$root/lib'),
    ...Directory('$root/packages')
        .listSync()
        .whereType<Directory>()
        .map((d) => Directory('${d.path}/lib')),
  ].where((d) => d.existsSync());
  final files = [
    for (final d in dirs)
      ...d
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart')),
  ]..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    final rel = f.path.substring(root.length + 1);
    final source = f.readAsStringSync();
    final unit = parseString(content: source, throwIfDiagnostics: false).unit;
    if (answers) tree.add(rel, unit);
    extractInto(contract, rel, source, server: server, shared: shared, parsed: unit);
  }
  if (answers) contract.answers = followAnswers(tree, contract);
  return contract;
}

/// The lines of the check, function and path with a tab between, as the section `not_given`:
/// per function the paths its own server has no name for.
Map<String, List<String>> notGivenOf(Iterable<String> lines) {
  final byFunction = <String, List<String>>{};
  for (final line in lines) {
    if (line.split('\t') case [final function, final path]) {
      (byFunction[function] ??= []).add(path);
    }
  }
  return {
    for (final f in byFunction.keys.toList()..sort())
      f: byFunction[f]!..sort(),
  };
}

/// Takes over what a person declared in the contract [before] for the calls
/// whose name the syntax does not show: the functions they call, which count as
/// called and as not followed, and their places, which are settled by it.
void keepDeclared(Map<String, Object?> json, Map<String, Object?> before) {
  final declared = before['declared'] as Map<String, Object?>?;
  if (declared == null) return;
  json['declared'] = declared;
  final names = {
    for (final of in declared.values) ...(of! as List).cast<String>(),
  };
  final functions = json['functions']! as Map<String, Object?>;
  final known = before['functions']! as Map<String, Object?>;
  json['functions'] = {
    for (final f in {...functions.keys, ...names}.toList()..sort())
      f: functions[f] ?? known[f],
  };
  if (json['answers'] case final Map<String, Object?> answers) {
    final open = (json['answers_not_followed']! as List).cast<String>();
    json['answers_not_followed'] = {
      ...open,
      ...names.where((f) => !answers.containsKey(f)),
    }.toList()..sort();
  }
  if (json['unresolved'] case final List<Object?> sites) {
    final left = [
      for (final s in sites)
        if (!declared.containsKey(s)) s,
    ];
    left.isEmpty ? json.remove('unresolved') : json['unresolved'] = left;
  }
}

void main(List<String> args) {
  String? option(String name) {
    final i = args.indexOf(name);
    return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
  }

  final root = option('--root') ?? '.';
  final out = option('--write');
  final source = option('--source');
  final contract = extractTree(Directory(root).absolute.path, answers: true);
  final json = contract.toJson(source: source);
  if (contract.unresolved.isNotEmpty) {
    json['unresolved'] = contract.unresolved;
  }
  if (option('--not-given') case final lines?) {
    json['not_given'] = notGivenOf(File(lines).readAsLinesSync());
  }
  if (out != null) {
    final before = File(out).existsSync() ? jsonDecode(File(out).readAsStringSync()) as Map<String, Object?> : null;
    if (before != null) keepDeclared(json, before);
    putKinds(json, root, before);
    final me = File('$root/contracts/me/operations.txt');
    if (me.existsSync()) json['me'] = releasedMeOperations(parseMeContract(me.readAsStringSync()));
    File(out)
      ..createSync(recursive: true)
      ..writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(json)}\n',
      );
  }
  stdout.writeln(
    '${contract.functions.length} functions, '
    '${contract.tables.length} tables, '
    '${contract.unresolved.length} calls with a name the syntax does not show',
  );
  for (final u in contract.unresolved) {
    stdout.writeln('  unresolved: $u');
  }
}
