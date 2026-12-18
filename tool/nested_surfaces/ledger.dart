// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5219 -- the ledger of the nested surfaces no test reaches yet: one file per module under
// docs/testing/nested_surfaces/, each `{"debt": {key: n}, "excluded": {key: reason}}`. A surface is reached when a
// test (outside test/lint) names the widget it builds or the public function that opens it: the floor of the
// evidence, never a claim that the surface passed. The tool only lowers a debt; a new surface is reached by a test or excluded
// with its reason. acceptance.json traces the audit's findings to the source they are proved on.
import 'dart:convert';
import 'dart:io';

import 'scan.dart';

/// Where the ledger lives, from the repository root.
const ledgerDir = 'docs/testing/nested_surfaces';

/// The command that lowers the ledger, printed by every failure.
const ledgerCommand = 'dart run tool/nested_surfaces.dart';

/// The rules of the audit an acceptance row may name (#5219, 17 Dec).
const uxRules = {'UX-01', 'UX-02', 'UX-03', 'UX-04', 'UX-05', 'UX-06', 'UX-07', 'UX-08', 'UX-09', 'UX-10'};

/// The debt (untested surfaces per key) and the exclusions (key -> reason) of one module.
class ModuleLedger {
  ModuleLedger({Map<String, int>? debt, Map<String, String>? excluded})
    : debt = debt ?? {},
      excluded = excluded ?? {};

  final Map<String, int> debt;
  final Map<String, String> excluded;

  bool get isEmpty => debt.isEmpty && excluded.isEmpty;

  factory ModuleLedger.fromJson(Map<String, Object?> json) => ModuleLedger(
    debt: {for (final e in ((json['debt'] ?? {}) as Map).entries) e.key as String: e.value as int},
    excluded: {for (final e in ((json['excluded'] ?? {}) as Map).entries) e.key as String: e.value as String},
  );

  String toJson() {
    const encoder = JsonEncoder.withIndent('  ');
    final sortedDebt = {for (final k in debt.keys.toList()..sort()) k: debt[k]};
    final sortedExcluded = {for (final k in excluded.keys.toList()..sort()) k: excluded[k]};
    return '${encoder.convert({'debt': sortedDebt, 'excluded': sortedExcluded})}\n';
  }
}

/// The ledger of every module, read from [root].
Map<String, ModuleLedger> readLedger(String root) {
  final dir = Directory('$root/$ledgerDir');
  if (!dir.existsSync()) return {};
  return {
    for (final f in dir.listSync().whereType<File>())
      if (f.path.endsWith('.json') && !f.path.endsWith('acceptance.json'))
        f.uri.pathSegments.last.replaceAll('.json', ''): ModuleLedger.fromJson(
          jsonDecode(f.readAsStringSync()) as Map<String, Object?>,
        ),
  };
}

/// Writes [ledger] under [root]: one file per module, none for an empty one.
void writeLedger(String root, Map<String, ModuleLedger> ledger) {
  final dir = Directory('$root/$ledgerDir')..createSync(recursive: true);
  for (final f in dir.listSync().whereType<File>()) {
    if (f.path.endsWith('.json') && !f.path.endsWith('acceptance.json')) f.deleteSync();
  }
  for (final MapEntry(key: module, value: l) in ledger.entries) {
    if (!l.isEmpty) File('${dir.path}/$module.json').writeAsStringSync(l.toJson());
  }
}

/// The names the tests (outside test/lint) write: identifiers, and `A.b` pairs for a static opener.
Set<String> testCorpus(String root) {
  final names = <String>{};
  for (final f in Directory('$root/test').listSync(recursive: true).whereType<File>()) {
    final path = f.path.replaceAll(r'\', '/');
    if (!path.endsWith('.dart') || path.contains('/test/lint/')) continue;
    for (final m in _name.allMatches(f.readAsStringSync())) {
      names.add(m.group(0)!);
    }
  }
  return names;
}

final _name = RegExp(r'[A-Za-z_$][\w$]*(?:\.[A-Za-z_$][\w$]*)?');

/// Whether a test names the surface's widget or opener.
bool reached(NestedSurface s, Set<String> corpus) => s.testNames.any((n) => corpus.contains(n));

/// The surfaces no test reaches, counted per key and grouped per module.
Map<String, Map<String, int>> unreached(Iterable<NestedSurface> surfaces, Set<String> corpus) {
  final out = <String, Map<String, int>>{};
  for (final s in surfaces) {
    if (reached(s, corpus)) continue;
    final keys = out[s.module] ??= {};
    keys[s.key] = (keys[s.key] ?? 0) + 1;
  }
  return out;
}

/// What is wrong between the surfaces and [ledger]: a surface the ledger does not cover, an exclusion of nothing or
/// without its reason, a key in the wrong module's file. A debt above what is left is not wrong here (a branch that
/// adds a test must not turn another branch red on merge): [ledgerSlack] names it, and the tool lowers it.
List<String> ledgerProblems(Iterable<NestedSurface> surfaces, Set<String> corpus, Map<String, ModuleLedger> ledger) {
  final open = unreached(surfaces, corpus);
  final keys = {for (final s in surfaces) s.key: s.module};
  final problems = <String>[];
  for (final MapEntry(key: module, value: counts) in open.entries) {
    final l = ledger[module] ?? ModuleLedger();
    for (final MapEntry(key: key, value: n) in counts.entries) {
      if (l.excluded.containsKey(key)) continue;
      final debt = l.debt[key] ?? 0;
      if (n > debt) {
        problems.add('$key: $n surface(s) no test reaches, the ledger holds $debt -- name its widget or its opener in a '
            'test, or exclude it in $ledgerDir/$module.json with the reason');
      }
    }
  }
  for (final MapEntry(key: module, value: l) in ledger.entries) {
    for (final key in l.debt.keys) {
      if (keys[key] != null && keys[key] != module) problems.add('$key: listed in $module.json, belongs to ${keys[key]}');
      if (l.excluded.containsKey(key)) problems.add('$key: both a debt and excluded');
    }
    for (final MapEntry(key: key, value: reason) in l.excluded.entries) {
      if (!keys.containsKey(key)) problems.add('$key: excluded, but no such surface -- remove the line');
      if (reason.trim().isEmpty) problems.add('$key: excluded without a reason');
    }
  }
  return problems;
}

/// The debts above what is left, as `key: debt -> left`: what the next run of the tool lowers.
List<String> ledgerSlack(Iterable<NestedSurface> surfaces, Set<String> corpus, Map<String, ModuleLedger> ledger) {
  final open = unreached(surfaces, corpus);
  return [
    for (final MapEntry(key: module, value: l) in ledger.entries)
      for (final MapEntry(key: key, value: debt) in l.debt.entries)
        if (debt > (open[module]?[key] ?? 0)) '$key: $debt -> ${open[module]?[key] ?? 0}',
  ];
}

/// The ledger lowered to what is left: each debt to the surfaces still unreached. A surface that moved (a file split, a
/// renamed widget) takes the debt its module freed for the same kind of surface; anything beyond is refused.
({Map<String, ModuleLedger> ledger, List<String> refused}) lowerLedger(
  Iterable<NestedSurface> surfaces,
  Set<String> corpus,
  Map<String, ModuleLedger> ledger,
) {
  final open = unreached(surfaces, corpus);
  final out = <String, ModuleLedger>{};
  final refused = <String>[];
  for (final module in {...ledger.keys, ...open.keys}) {
    final before = ledger[module] ?? ModuleLedger();
    final counts = {
      for (final MapEntry(:key, :value) in (open[module] ?? const <String, int>{}).entries)
        if (!before.excluded.containsKey(key)) key: value,
    };
    // What each kind of surface (`launcher>Builds`) may carry in this module: the debt it had.
    final pool = <String, int>{};
    for (final MapEntry(:key, :value) in before.debt.entries) {
      pool[_kind(key)] = (pool[_kind(key)] ?? 0) + value;
    }
    final debt = <String, int>{};
    for (final MapEntry(:key, :value) in counts.entries) {
      final kept = value < (before.debt[key] ?? 0) ? value : (before.debt[key] ?? 0);
      debt[key] = kept;
      pool[_kind(key)] = (pool[_kind(key)] ?? 0) - kept;
    }
    for (final MapEntry(:key, :value) in counts.entries) {
      final missing = value - debt[key]!;
      if (missing == 0) continue;
      final free = pool[_kind(key)] ?? 0;
      final taken = missing < free ? missing : free;
      debt[key] = debt[key]! + taken;
      pool[_kind(key)] = free - taken;
      if (taken < missing) refused.add('$key: ${missing - taken} new surface(s) no test reaches');
    }
    debt.removeWhere((_, n) => n == 0);
    final keys = {for (final s in surfaces) s.key};
    out[module] = ModuleLedger(
      debt: debt,
      excluded: {
        for (final MapEntry(:key, :value) in before.excluded.entries)
          if (keys.contains(key)) key: value,
      },
    );
  }
  return (ledger: out, refused: refused);
}

String _kind(String key) => key.substring(key.indexOf('::') + 2);

/// One finding of the audit traced to the source it is proved on.
typedef AcceptanceRow = ({int issue, List<String> rules, String source, String proof});

/// The acceptance rows, read from [root].
List<AcceptanceRow> readAcceptance(String root) {
  final rows = jsonDecode(File('$root/$ledgerDir/acceptance.json').readAsStringSync()) as List<Object?>;
  return [
    for (final r in rows.cast<Map<String, Object?>>())
      (
        issue: r['issue']! as int,
        rules: (r['rules']! as List<Object?>).cast<String>(),
        source: r['source']! as String,
        proof: r['proof']! as String,
      ),
  ];
}

/// What is wrong with an acceptance row: an unknown rule, a source that is gone, no proof named.
List<String> acceptanceProblems(String root, List<AcceptanceRow> rows) => [
  for (final r in rows) ...[
    for (final rule in r.rules)
      if (!uxRules.contains(rule)) '#${r.issue}: unknown rule $rule',
    if (r.rules.isEmpty) '#${r.issue}: no rule',
    if (!File('$root/${r.source}').existsSync()) '#${r.issue}: ${r.source} is gone',
    if (r.proof.trim().isEmpty) '#${r.issue}: no proof named',
  ],
];
