// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Writes every place a new feature flag needs, then runs the generators those places own.
//
//   dart run tool/new_feature.dart <key> --part records [--requires salesOrders] --surface money \
//     --process billingPayments/invoicing --level money/invoices --name "…" --description "…" \
//     --when-off "shown:…" | "keeps:…" | "refuses:function,function:…" \
//     [--default-on] [--migration supabase/migrations/NNNN_name.sql]
//
// --when-off says, for a developer, what the switch does when it is off: only what is shown goes, a stored value keeps
// applying, or the server refuses these functions.
//
// Every argument is checked before the first write. The flag is off by default and declared beta. What the command
// cannot decide (the Demo scenario, the translations, the routes, the server's gate) it prints at the end. It runs no
// analyser and no test: the lints stay the check.
//
// Exit 0: done. Exit 2: refused, nothing written. Exit 1: a generator failed after the files were written; the message
// says which.
import 'dart:convert';
import 'dart:io';

import 'new_feature/migration.dart';
import 'new_feature/plan.dart';
import 'preflight/preflight.dart';

void main(List<String> args) => exitCode = run(args);

/// Runs the command with [args] in the current directory, the repository's root, and answers its exit code.
int run(List<String> args) {
  final FeaturePlan plan;
  try {
    plan = planFeature(FeatureRequest.parse(args), '.');
  } on NewFeatureRefusal catch (refusal) {
    stderr.writeln('new_feature: $refusal\nnothing was written');
    return 2;
  }
  final request = plan.request;
  try {
    plan.write();
    plan.texts.keys.forEach(_wrote);
    final statements = _serverStatements(request);
    if (request.migration case final path?) {
      final file = File(path);
      file.writeAsStringSync(
        migrationWith(
          file.existsSync() ? file.readAsStringSync() : null,
          statements,
          number: request.migrationNumber!,
          header: '${request.name}: the feature ${request.key}. ${request.description}',
        ),
      );
      _wrote(path);
    }
    _fileGenerators([...plan.texts.keys, ?request.migration]).forEach(_generate);
    stdout.writeln(_leftToDo(request, statements));
    return 0;
  } on NewFeatureRefusal catch (refusal) {
    stderr.writeln('new_feature: $refusal\nthe files listed above are written; the generators after this one did not run');
    return 1;
  }
}

/// Says that [path] was written.
void _wrote(String path) => stdout.writeln('wrote $path');

/// Runs a generator, given as a person would type it, and answers what it printed.
String _generate(String command) {
  stdout.writeln('\$ $command');
  final parts = command.split(' ');
  final result = Process.runSync(parts.first, parts.sublist(1), stdoutEncoding: utf8, stderrEncoding: utf8);
  if (result.exitCode != 0) {
    throw NewFeatureRefusal('$command failed (${result.exitCode})\n${result.stdout}${result.stderr}');
  }
  return result.stdout as String;
}

/// What the server needs to know the feature: its registry row, its template field, the builtin templates that name
/// every feature, and the setup catalogue whose level now lists it.
String _serverStatements(FeatureRequest request) {
  final migrations = {
    for (final f in Directory(migrationsPath).listSync().whereType<File>())
      if (f.path.endsWith('.sql')) f.path.split('/').last: f.readAsStringSync(),
  };
  final registry = _generate('dart run tool/build_feature_registry_sql.dart');
  final fields = _generate('dart run tool/build_template_field_registry_sql.dart');
  final before = _templates();
  _generate('dart run tool/build_builtin_templates.dart');
  final templates = [
    for (final e in _templates().entries)
      if (before[e.key] != e.value)
        if (jsonDecode(e.value) case {'key': final String key, 'configuration': final Object? configuration})
          '-- the builtin template $key names every feature (dart run tool/build_builtin_templates.dart)\n'
              '${templateUpsert(key, configuration, migrations)}',
  ];
  final catalogue = changedFunctions(_generate('dart run tool/build_setup_steps.dart'), migrations);
  return [
    printedRows(registry, 'FEATURE REGISTRY ROWS'),
    printedRows(fields, 'TEMPLATE FIELD ROWS'),
    ...templates,
    '-- the level ${request.level} lists ${request.key} (dart run tool/build_setup_steps.dart)\n$catalogue',
  ].join('\n\n');
}

/// The builtin templates' text by path.
Map<String, String> _templates() => {
  for (final f in Directory('supabase/templates').listSync().whereType<File>())
    if (f.path.endsWith('.json')) f.path: f.readAsStringSync(),
};

/// The file generators [paths] own, in the order preflight runs them.
List<String> _fileGenerators(List<String> paths) {
  const done = {
    'dart run tool/build_feature_registry_sql.dart',
    'dart run tool/build_builtin_templates.dart',
    // records what the reference project has applied, which a new migration is not yet
    'dart run tool/record_applied_migrations.dart',
  };
  const last = 'dart run tool/capability_evidence.dart';
  final selected = [for (final step in preflightSteps(paths)) step.command];
  return [
    for (final command in selected)
      if (!done.contains(command) && command != last) command,
    // preflight does not list these two: the setup levels own the first, the ARB texts the second
    'dart run tool/level_parity.dart',
    'dart run tool/recorder_vocabulary.dart',
    // fingerprints lib/, so it reads what the others wrote
    last,
  ];
}

/// What is left to a person, and the server's [statements] when no migration took them.
String _leftToDo(FeatureRequest request, String statements) {
  final translations = [for (final locale in featureLocales.skip(1)) '     ${request.fragment(locale)}'];
  final sections = [
    'Left to do',
    '1. Translate these eight strings (test/i18n/arb_identical_test.dart is red until then), then run\n'
        '   dart run tool/build_arb.dart && dart run tool/build_l10n.dart\n'
        '${translations.join('\n')}',
    '2. The Demo scenario: complete this entry and put it before the closing brace of _scenarios in\n'
        '   test/core/demo/demo_scenarios_test.dart. Use _state for something the seeds hold. A house other than the\n'
        '   reference business is named with business: and its reason in _elsewhere.\n\n'
        '  ${request.reference}: _action(\n'
        '    _owner,\n'
        "    '<who does what in the Demo, and what they see>',\n"
        '    (w) async {\n'
        '      // <do it on the seeded data and return whether it worked>\n'
        '    },\n'
        '  ),',
    '3. The routes of its screens, each with its guard and its rule (lib/app/router.dart).',
    "4. The server's gate: public.feature_effective(workspace, '${request.key}') in every function that acts for it.",
    '5. If a setup step sets the feature up, move it from _switches ($setupStepTestPath)\n'
        '   to setupStepTakesIn ($featureDomain/setup_step_reach.dart).',
    if (request.migration == null)
      '6. The migration: put these statements in it, and its number as `since:` in the manifest entry.\n\n$statements'
    else
      '6. The schema files under supabase/schema and the instance contract: copy them from the database run.',
    if (request.whenOff.needsSentence)
      '7. The sentence an owner reads while the switch is off, because its stored values keep applying: a key\n'
          '   ${request.arbKey.replaceFirst('feature', 'featureWhenOff')} in lib/l10n/_fragments/feature_when_off_*.arb and its line in ownWhenOffSentence\n'
          '   (lib/features/workspace/presentation/feature_when_off_copy.dart). feature_when_off_test.dart is red until then.',
  ];
  return '\n${sections.join('\n\n')}';
}
