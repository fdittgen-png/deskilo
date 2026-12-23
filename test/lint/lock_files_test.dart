// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A lock file names every package that its pubspec asks for, also through the packages of this repository it uses. The
// component catalogue has one of its own and is built once a week: a package the app had taken on was missing there, and
// nobody saw it for days.
// test-inventory: structure is the invariant — pub reads these files, the app never does.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// The folders whose lock file is kept in git.
const _locked = ['./', 'tool/devtools/skills/', 'tool/widgetbook/'];

/// The published packages that the package in [folder] needs when it runs, with those of the packages of this
/// repository it uses. [visited] holds the folders read so far, so that two packages may use a third one.
Set<String> neededBy(Uri folder, Set<Uri> visited) {
  if (!visited.add(folder)) return {};
  final spec = loadYaml(File.fromUri(folder.resolve('pubspec.yaml')).readAsStringSync()) as YamlMap;
  final needed = <String>{};
  for (final MapEntry(key: name as String, :value) in (spec['dependencies'] as YamlMap? ?? YamlMap()).entries) {
    if (value case {'path': final String path}) {
      needed.addAll(neededBy(folder.resolve('$path/'), visited));
    } else if (value is! YamlMap || !value.containsKey('sdk')) {
      needed.add(name);
    }
  }
  return needed;
}

void main() {
  for (final folder in _locked) {
    test('the lock file of $folder names every package that is needed', () {
      final lock = loadYaml(File('${folder}pubspec.lock').readAsStringSync()) as YamlMap;
      final named = (lock['packages'] as YamlMap).keys.toSet();
      final missing = neededBy(Directory.current.uri.resolve(folder), {}).difference(named);
      expect(missing, isEmpty, reason: 'run "flutter pub get" in $folder and commit its pubspec.lock');
    });
  }

  test('a package is needed through the packages of this repository too', () {
    expect(neededBy(Directory.current.uri.resolve('tool/widgetbook/'), {}), containsAll(['widgetbook', 'unorm_dart']));
  });
}
