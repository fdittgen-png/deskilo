// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5009 -- every feature keeps the feature-first shape: its code lives in domain/, data/, application/, providers/
// and presentation/ of lib/features/<feature>/. A file directly under the feature, or in a folder of its own beside
// those five, is either on the list below with the reason it is there, or a finding. The list only shrinks: an entry
// nothing matches any more fails until it is deleted, so a folder moved into the shape stays moved. A feature added
// tomorrow has no entry, so it has the shape from its first commit.
//
// A finding is named by the feature and the first segment under it (`task_recorder/guide`, `kiosk/device_pin.dart`):
// one entry covers a whole off-shape folder. Generated files (`*.g.dart`, `*.freezed.dart`) follow their source.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The folders of the shape.
const _shape = {'domain', 'data', 'application', 'providers', 'presentation'};

/// Off-shape code today, and why it is there. Only shrinks.
const Map<String, String> _offShape = {
  'kiosk/device_pin.dart': 'the kiosk device PIN predates the shape: one file, its domain rule and storage together',
  'task_recorder/export':
      'the recorder\'s Word and package exporters, a toolchain of their own (#3828 moves it out of '
      'the first download)',
  'task_recorder/guide': 'the guided tour runtime, a sub-module of the recorder with its own layers inside',
  'task_recorder/offline':
      'the offline recorder tool, a sub-module of the recorder',
  'task_recorder/package':
      'the recorded-guide package format, a sub-module of the recorder',
  'task_recorder/storyboard':
      'the storyboard model and renderer, a sub-module of the recorder',
  // #5008 -- the freelance projects (#5004) arrived flat; lane C moves them into the shape
  'projects/project_dates.dart':
      'arrived flat with #5004; moved into domain/ by #5008',
  'projects/project_store.dart':
      'arrived flat with #5004; moved into data/ by #5008',
  'projects/projects.dart':
      'arrived flat with #5004; split into the layers by #5008',
};

bool _generated(String path) =>
    path.endsWith('.g.dart') || path.endsWith('.freezed.dart');

/// Every off-shape place of every feature: `<feature>/<first segment>`.
Set<String> _findings() {
  final out = <String>{};
  for (final feature in Directory(
    'lib/features',
  ).listSync().whereType<Directory>()) {
    final name = feature.uri.pathSegments.where((s) => s.isNotEmpty).last;
    for (final file in feature.listSync(recursive: true).whereType<File>()) {
      final path = file.path.replaceAll('\\', '/');
      if (!path.endsWith('.dart') || _generated(path)) continue;
      final rest = path.substring(
        path.indexOf('lib/features/$name/') + 'lib/features/$name/'.length,
      );
      final first = rest.split('/').first;
      if (_shape.contains(first)) continue;
      out.add('$name/$first');
    }
  }
  return out;
}

void main() {
  final findings = _findings();

  test('every feature keeps the feature-first shape, or its exception is on the list with its reason', () {
    final fresh = [
      for (final f in findings)
        if (!_offShape.containsKey(f)) f,
    ]..sort();
    expect(
      fresh,
      isEmpty,
      reason:
          'code of a feature lives in ${_shape.join('/, ')}/; move these into the shape (a new feature has it from '
          'its first commit):\n${fresh.join('\n')}',
    );
  });

  test('the list only shrinks: an exception that no longer exists is deleted', () {
    final stale = [
      for (final key in _offShape.keys)
        // a feature that has not reached this branch yet (projects, until #5004 is merged in) keeps its entry
        if (Directory('lib/features/${key.split('/').first}').existsSync() &&
            !findings.contains(key))
          key,
    ]..sort();
    expect(
      stale,
      isEmpty,
      reason:
          'these are back in the shape: delete their lines\n${stale.join('\n')}',
    );
  });

  test(
    'a finding names the feature and its first segment, generated files aside',
    () {
      expect(
        _generated('a/b.g.dart') &&
            _generated('a/b.freezed.dart') &&
            !_generated('a/b.dart'),
        isTrue,
      );
      expect(findings.every((f) => f.split('/').length == 2), isTrue);
    },
  );
}
