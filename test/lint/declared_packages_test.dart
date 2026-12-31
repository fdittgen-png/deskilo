// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5858 -- the app and its packages declare no package that nothing imports. Hive stood in pubspec.yaml for half a year as the
// store of the read cache, and no file ever opened it: every build fetched it, the documents named it, and its updates were
// watched.
//
// What is shipped is imported by `lib/`, what only the work on it needs by a test, a tool or `lib/`. A package that runs
// without an import, at a build or in the analyzer, stands in [_runsAlone] with what runs it.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

import '../../tool/lib_roots.dart';
import 'lint_sources.dart';

const _runsAlone = <String, String>{
  'build_runner': 'the command that writes the generated files',
  'deskilo_asset_gzip': 'a transformer of the assets in pubspec.yaml: it packs the instance bundle',
  'flutter_launcher_icons':
      'the command that writes the icons of each platform',
  'flutter_lints': 'included by analysis_options.yaml',
  'freezed': 'the generator behind freezed_annotation',
  'lints': 'included by the analysis_options.yaml of a package',
  'riverpod_generator': 'the generator behind riverpod_annotation',
  'riverpod_lint': 'the rules of providers in the analyzer',
};

final _import = RegExp(
  r'''^\s*(?:import|export)\s[^;]*?['"]package:(\w+)/|\bif\s*\([^)]*\)\s*['"]package:(\w+)/''',
  multiLine: true,
);

/// The packages that [code] imports or exports.
Set<String> _importedBy(String code) => {
  for (final m in _import.allMatches(code)) (m[1] ?? m[2])!,
};

/// The packages that [pubspec] declares and neither [app] nor, for those of the work on it, [work] imports.
Set<String> _unused(
  String pubspec, {
  required Set<String> app,
  required Set<String> work,
}) {
  final declared = loadYaml(pubspec) as YamlMap;
  // What comes with the SDK is fetched by nobody.
  Iterable<String> names(String of) => [
    for (final MapEntry(key: name, value: from)
        in (declared[of] as YamlMap? ?? const {}).entries)
      if (from is! YamlMap || !from.containsKey('sdk')) '$name',
  ];
  return {
    ...names('dependencies').where((name) => !app.contains(name)),
    ...names('dev_dependencies')
        .where((name) => !app.contains(name) && !work.contains(name)),
  };
}

void main() {
  test(
    'a package is imported in any of the ways Dart has; a mention is none',
    () {
      expect(
        _importedBy('''
import 'package:a/a.dart';
export "package:b/b.dart" show B;
import 'stub.dart'
    if (dart.library.io) 'package:c/c.dart';
// import 'package:d/d.dart';
const text = 'package:e/e.dart';
'''),
        {'a', 'b', 'c'},
      );
    },
  );

  test('a package only a test imports is not shipped with the app', () {
    const pubspec =
        'dependencies:\n  flutter:\n    sdk: flutter\n  shipped: 1\n  tested: 1\ndev_dependencies:\n  helps: 1\n  forgotten: 1\n';
    expect(_unused(pubspec, app: {'shipped'}, work: {'tested', 'helps'}), [
      'tested',
      'forgotten',
    ]);
  });

  final imports = {
    for (final f in handWrittenDartFilesIn([
      'lib',
      'test',
      'tool',
      'integration_test',
      'packages',
    ]))
      f.path.replaceAll(r'\', '/'): _importedBy(f.readAsStringSync()),
  };

  /// What the package at [root] declares and does not import.
  Set<String> unusedAt(String root) {
    Set<String> importedIn(List<String> folders) => {
      for (final MapEntry(key: path, value: names) in imports.entries)
        if (folders.any((folder) => path.startsWith('$root$folder/'))) ...names,
    };
    return _unused(
      File('${root}pubspec.yaml').readAsStringSync(),
      app: importedIn(['lib']),
      work: importedIn(['test', 'tool', 'integration_test']),
    );
  }

  final unused = {
    for (final root in [
      '',
      for (final lib in packageLibRoots())
        lib.substring(0, lib.length - 'lib'.length),
    ])
      '${root}pubspec.yaml': unusedAt(root),
  };

  test('no package is declared that nothing imports', () {
    expect(
      [
        for (final MapEntry(key: pubspec, value: names) in unused.entries)
          for (final name in names)
            if (!_runsAlone.containsKey(name)) '$pubspec: $name',
      ],
      isEmpty,
      reason:
          'take it out of pubspec.yaml, or move it to dev_dependencies where only tests and tools import it; one that runs '
          'without an import stands in _runsAlone with what runs it',
    );
  });

  test('every package of the list is declared, and needs the list', () {
    expect(
      _runsAlone.keys.toSet().difference({...unused.values.expand((n) => n)}),
      isEmpty,
      reason: 'take it out of _runsAlone',
    );
  });
}
