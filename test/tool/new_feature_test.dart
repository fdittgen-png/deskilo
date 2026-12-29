// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The new-feature command writes one entry in every hand-written place of a flag, and refuses before the first write.
// It runs here over a copy of the real files, so an anchor that moves in the repository fails here, not at its next use.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/new_feature/migration.dart';
import '../../tool/new_feature/plan.dart';

/// The arguments of a complete command, each replaceable by [changes]; a null value leaves the option out.
List<String> _command([Map<String, String?> changes = const {}]) {
  final options = <String, String?>{
    '--part': 'records',
    '--requires': 'salesOrders',
    '--surface': 'money',
    '--process': 'billingPayments/invoicing',
    '--level': 'money/invoices',
    '--name': 'Throwaway "flag"',
    '--description': "A customer's flag that is thrown away.",
    '--when-off': "shown:the row of a customer's thrown away flag",
    ...changes,
  };
  return [
    'throwawayFlag',
    for (final e in options.entries)
      if (e.value != null) ...[e.key, e.value!],
  ];
}

/// Copies what the command reads and writes into a temporary root, so no test touches the repository.
Directory _copy() {
  final root = Directory.systemTemp.createTempSync('new_feature');
  final sources = [
    for (final folder in [
      '$featureDomain/',
      '$featureDomain/levels/',
    ])
      ...Directory(folder).listSync().whereType<File>().map((f) => f.path),
    featureNamesPath,
    featureCopyPath,
    workspaceFeatureTestPath,
    featuresScreenTestPath,
    setupStepTestPath,
    availabilityGoldenPath,
    schemaVersionPath,
    'docs/design/CODE_HEALTH_BASELINE.json',
  ];
  for (final path in sources) {
    File('${root.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync(File(path).readAsStringSync());
  }
  Directory('${root.path}/$fragmentsDir').createSync(recursive: true);
  File('${root.path}/$migrationsPath/0001_first.sql')
    ..createSync(recursive: true)
    ..writeAsStringSync('select 1;');
  return root;
}

/// Every file under [root] with its text, to tell that nothing changed.
Map<String, String> _tree(Directory root) => {
  for (final f in root.listSync(recursive: true).whereType<File>()) f.path: f.readAsStringSync(),
};

/// Matches the refusal whose sentence contains every one of [parts].
Matcher _refused(List<String> parts) => throwsA(
  isA<NewFeatureRefusal>().having((r) => r.message, 'message', allOf([for (final p in parts) contains(p)])),
);

void main() {
  late Directory root;
  setUp(() => root = _copy());
  tearDown(() => root.deleteSync(recursive: true));

  /// Plans [args] over the copy and writes the plan.
  FeaturePlan write(List<String> args) => planFeature(FeatureRequest.parse(args), root.path)..write();
  String read(String path) => File('${root.path}/$path').readAsStringSync();
  int count(String path, String text) => text.allMatches(read(path)).length;

  test('one entry in each hand-written file, and nothing else changes in them', () {
    final before = _tree(root);
    final plan = write(_command());
    const ref = 'WorkspaceFeature.throwawayFlag';
    expect(count('$featureDomain/workspace_feature.dart', '\n  throwawayFlag;'), 1);
    expect(count('$featureDomain/feature_manifest_records.dart', '$ref: FeatureManifestEntry('), 1);
    expect(read('$featureDomain/feature_manifest_records.dart'), contains('requires: WorkspaceFeature.salesOrders,\n    defaultOn: false,\n  ),\n};'));
    expect(count(featureNamesPath, '$ref => l10n.featureThrowawayFlagTitle,'), 1);
    expect(count(featureCopyPath, '$ref => l10n.featureThrowawayFlagDesc,'), 1);
    expect(count('$featureDomain/feature_lifecycle.dart', '$ref: _ownerBeta,'), 1);
    expect(count('$featureDomain/workspace_process.dart', '$ref,'), 1);
    expect(count('$featureDomain/levels/money_levels.dart', '$ref,'), 1);
    expect(count(workspaceFeatureTestPath, '$ref,'), 1);
    expect(count(workspaceFeatureTestPath, "'throwawayFlag': true,"), 1);
    expect(count(setupStepTestPath, '$ref,'), 1);
    expect(count(availabilityGoldenPath, '\nthrowawayFlag | everywhere | y y y'), 1);
    final counted = RegExp(r'featureManifest\.length - (\d+)');
    int off(String text) => int.parse(counted.firstMatch(text)!.group(1)!);
    expect(off(read(featuresScreenTestPath)), off(before['${root.path}/$featuresScreenTestPath']!) + 1);

    for (final locale in featureLocales) {
      final arb = jsonDecode(read('$fragmentsDir/throwaway_flag_$locale.arb')) as Map<String, Object?>;
      expect(arb['@@locale'], locale);
      expect(arb['featureThrowawayFlagTitle'], 'Throwaway "flag"');
      expect(arb['featureThrowawayFlagDesc'], "A customer's flag that is thrown away.");
      expect(arb.containsKey('@featureThrowawayFlagTitle'), locale == 'en');
    }

    final after = _tree(root);
    expect({for (final e in after.entries) if (before[e.key] != e.value) e.key}, {
      for (final path in plan.texts.keys) '${root.path}/$path',
    });
    for (final e in before.entries) {
      final kept = const LineSplitter().convert(after[e.key]!).toSet();
      final lost = const LineSplitter().convert(e.value).where((l) => !kept.contains(l)).toList();
      expect(lost.length, lessThanOrEqualTo(1), reason: '${e.key} lost $lost');
    }
  });

  test('what the switch does when it is off stands in the part of its parent, or of its surface', () {
    const table = '$featureDomain/feature_when_off_';
    write(_command());
    expect(read('${table}trade.dart') + read('${table}buying.dart') + read('${table}billing.dart'), contains(
      '\n  WorkspaceFeature.throwawayFlag: ShownNoMore(\n    "the row of a customer\'s thrown away flag",\n  ),\n};',
    ));
    root.deleteSync(recursive: true);
    root = _copy();
    write(_command({'--requires': null, '--surface': 'members', '--when-off': 'refuses:save_flag,drop_flag:the page of the flag'}));
    expect(read('${table}people.dart'), endsWith(
      "\n  WorkspaceFeature.throwawayFlag: Refuses(\n    ['save_flag', 'drop_flag'],\n    'the page of the flag',\n  ),\n};\n",
    ));
    root.deleteSync(recursive: true);
    root = _copy();
    write(_command({'--requires': null, '--surface': 'reserve', '--when-off': r'keeps:a stored price of 5 $ goes on'}));
    expect(read('${table}places.dart'), contains(
      "WorkspaceFeature.throwawayFlag: KeepsApplying(\n    'a stored price of 5 \\\$ goes on',\n  ),\n};",
    ));
  });

  test('a second run of the same key is refused and changes nothing', () {
    write(_command());
    final before = _tree(root);
    expect(() => write(_command()), _refused(['throwawayFlag', 'already']));
    expect(_tree(root), before);
  });

  test('a wrong argument is refused by name before the first write', () {
    final before = _tree(root);
    final refusals = <Map<String, String?>, List<String>>{
      {'--requires': 'noSuchParent'}: ['noSuchParent', '--requires'],
      {'--level': 'money/noSuchLevel'}: ['noSuchLevel', '--level'],
      {'--level': 'noSuchProcess/invoices'}: ['noSuchProcess', '--level'],
      {'--level': 'money/none'}: ['money/none', '--level'],
      {'--part': 'noSuchPart'}: ['noSuchPart', '--part', 'records'],
      {'--part': 'late'}: ['feature_manifest_late.dart', 'line'],
      {'--surface': 'noSuchSurface'}: ['noSuchSurface', '--surface', 'money'],
      {'--process': 'billingPayments/noSuch'}: ['billingPayments/noSuch', '--process'],
      {'--process': 'noSuch/invoicing'}: ['noSuch/invoicing', '--process'],
      {'--name': null}: ['--name'],
      {'--when-off': null}: ['--when-off', 'missing'],
      {'--when-off': 'hidden:the row of the flag'}: ['--when-off', 'shown:', 'keeps:', 'refuses:'],
      {'--when-off': 'shown:the row'}: ['--when-off', 'three words'],
      {'--when-off': 'refuses:the row of the flag'}: ['--when-off', 'functions'],
      {'--when-off': 'refuses:save_flag'}: ['--when-off', 'three words'],
      {'--name': 'A {brace}'}: ['--name'],
      {'--description': ' '}: ['--description'],
      {'--colour': 'red'}: ['--colour'],
      {'--migration': 'elsewhere/0002_x.sql'}: ['elsewhere/0002_x.sql', '--migration'],
      {'--migration': '$migrationsPath/0001_other.sql'}: ['0001_other.sql', '--migration'],
    };
    for (final e in refusals.entries) {
      expect(() => write(_command(e.key)), _refused(e.value), reason: '${e.key}');
    }
    expect(() => write(['Bad-Key', ..._command().skip(1)]), _refused(['Bad-Key']));
    expect(() => write([..._command(), '--default-on']), _refused(['salesOrders', '--default-on']));
    expect(_tree(root), before);
  });

  test('an anchor that is gone is an error naming the file, and nothing is written', () {
    final names = File('${root.path}/$featureNamesPath');
    names.writeAsStringSync(names.readAsStringSync().replaceFirst('String featureName(', 'String renamed('));
    final before = _tree(root);
    expect(() => write(_command()), _refused([featureNamesPath]));
    expect(_tree(root), before);
  });

  test('--default-on is a core flag that joins no default-off pin', () {
    final off = {for (final p in [workspaceFeatureTestPath, featuresScreenTestPath]) p: read(p)};
    write([..._command({'--requires': 'moneyTab'}), '--default-on']);
    final entry = read('$featureDomain/feature_manifest_records.dart').split('WorkspaceFeature.throwawayFlag: ').last;
    expect(entry, allOf(contains('tier: FeatureTier.core'), isNot(contains('defaultOn'))));
    expect({for (final p in off.keys) p: read(p)}, off);
  });

  test('every manifest part with room, every subprocess and every level that adds features takes a flag', () {
    for (final part in ['early', 'stock', 'organisation', 'shell', 'accounting', 'sessions']) {
      planFeature(FeatureRequest.parse(_command({'--part': part})), root.path);
    }
    final processes = processPaths(read('$featureDomain/workspace_process.dart'));
    final levels = levelPaths(root.path);
    expect(processes, contains('billingPayments/invoicing'));
    expect(levels, contains('money/invoices'));
    for (final p in processes) {
      planFeature(FeatureRequest.parse(_command({'--process': p})), root.path);
    }
    for (final l in levels) {
      planFeature(FeatureRequest.parse(_command({'--level': l})), root.path);
    }
  });

  test('a migration states the schema it needs, in the manifest and in the app', () {
    final plan = write(_command({'--migration': '$migrationsPath/9001_throwaway.sql'}));
    expect(plan.request.migrationNumber, 9001);
    expect(read('$featureDomain/feature_manifest_records.dart'), contains('since: 9001,'));
    expect(read(schemaVersionPath), contains('const int requiredSchemaVersion = 9001;'));
  });

  group('the migration text', () {
    const block = '-- BEGIN X\ninsert;\n-- END X';

    test('a new file gets its header and ends with its version marker', () {
      final sql = migrationWith(null, block, number: 9001, header: 'Throwaway flag');
      expect(sql, startsWith('-- SPDX-License-Identifier: AGPL-3.0-or-later\n-- risk: additive\n-- apps: additive\n'));
      expect(sql, endsWith("$block\n\nnotify pgrst, 'reload schema';\n\nselect public.set_deskilo_schema_version(9001);\n"));
    });

    test('an existing file keeps its text, and its marker stays last', () {
      const old = "-- mine\nselect 1;\n\nnotify pgrst, 'reload schema';\n\nselect public.set_deskilo_schema_version(9001);\n";
      final sql = migrationWith(old, block, number: 9001, header: '');
      expect(sql, "-- mine\nselect 1;\n\n$block\n\nnotify pgrst, 'reload schema';\n\nselect public.set_deskilo_schema_version(9001);\n");
    });

    test('a printed function no migration changed is left out; a changed one names what it restates', () {
      String fn(String name, String body) =>
          'create or replace function public.$name()\nas \$fn\$ $body \$fn\$;\nrevoke execute on function public.$name() from public;';
      final printed = 'Running build hooks...${fn('steps', 'a')}\n\n${fn('levels', 'new')}\n';
      final migrations = {'0007_a.sql': fn('steps', 'a'), '0009_b.sql': fn('levels', 'old')};
      expect(changedFunctions(printed, migrations), '-- restates 0009\n${fn('levels', 'new')}');
    });

    test('a template is the newest upsert with its configuration replaced', () {
      String upsert(String cfg) =>
          "insert into public.workspace_templates\nvalues (\n  'one',\n  \$cfg\$$cfg\$cfg\$\n)\n  floor_plan = excluded.floor_plan;";
      final migrations = {'0001_a.sql': upsert('{"a":1}'), '0002_b.sql': 'x;\n${upsert('{"a":2}')}\ny;'};
      expect(templateUpsert('one', {'a': 3}, migrations), upsert('{"a":3}'));
      expect(() => templateUpsert('two', {'a': 3}, migrations), _refused(['two']));
      // the ready-made ones have their key behind the word and no plan at the end
      String ready(String cfg) =>
          "insert into public.workspace_templates (key, configuration) values ('two',\n  \$cfg\$$cfg\$cfg\$)\n"
          'on conflict (key) do update set configuration = excluded.configuration;';
      expect(templateUpsert('two', {'a': 3}, {...migrations, '0003_c.sql': ready('{"a":1}')}), ready('{"a":3}'));
    });
  });
}
