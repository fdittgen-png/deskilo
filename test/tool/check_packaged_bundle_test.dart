// SPDX-License-Identifier: AGPL-3.0-or-later
//
// No package reaches people without the file that sets up a server, or with an old one. The packages here are made up: the
// folders and archives of each platform with only this file in them.
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:deskilo_asset_gzip/deskilo_asset_gzip.dart';
import 'package:deskilo_asset_gzip/instance_bundle_source.dart';
import 'package:deskilo_asset_gzip/instance_bundle_transformer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/check_packaged_bundle.dart';

/// Where the file stands in the package of each platform, archives first.
const _places = {
  'app-release.aab': 'base/assets/flutter_assets/assets/instance/bundle.json',
  'app-release.apk': 'assets/flutter_assets/assets/instance/bundle.json',
  'Runner.ipa': 'Payload/Runner.app/Frameworks/App.framework/flutter_assets/assets/instance/bundle.json',
  'DesKilo.app':
      'Contents/Frameworks/App.framework/Versions/A/Resources/flutter_assets/assets/instance/bundle.json',
  'Release': 'data/flutter_assets/assets/instance/bundle.json',
  'web': 'b/0123abc/assets/assets/instance/bundle.json',
};

/// The unpacked bundle of a repository whose newest migration is [newest].
List<int> _bundle(int newest, {String sql = 'select 1;'}) => instanceBundleBytes(
  instanceBundleOf([
    for (var n = 1; n <= newest; n++)
      InstanceSource('supabase/migrations/${'$n'.padLeft(4, '0')}_x.sql', sql.codeUnits),
    InstanceSource('supabase/functions/pay/index.ts', 'export {};'.codeUnits),
  ]),
);

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('packages'));
  tearDown(() => folder.deleteSync(recursive: true));

  /// Makes the package [name] with [files] in it and returns its path.
  String package(String name, Map<String, List<int>> files) {
    final path = '${folder.path}/$name';
    if (File(_places[name]!).path.startsWith(RegExp('base/|assets/|Payload/'))) {
      final archive = Archive();
      for (final f in files.entries) {
        archive.addFile(ArchiveFile.bytes(f.key, f.value));
      }
      File(path).writeAsBytesSync(ZipEncoder().encodeBytes(archive));
    } else {
      Directory(path).createSync(recursive: true);
      for (final f in files.entries) {
        File('$path/${f.key}')
          ..createSync(recursive: true)
          ..writeAsBytesSync(f.value);
      }
    }
    return path;
  }

  final wanted = _bundle(12);
  final cases = <String, (List<int>?, Matcher)>{
    'right': (gzipDeterministic(wanted), isEmpty),
    'missing': (null, contains(contains('holds no assets/instance/bundle.json'))),
    'old': (gzipDeterministic(_bundle(11)), contains(allOf(contains('newest migration is 0011'), contains('is 0012')))),
    'of the same number with another text': (
      gzipDeterministic(_bundle(12, sql: 'select 2;')),
      contains(contains('was made from other sources')),
    ),
    'the small file': (instanceBundlePlaceholder.codeUnits, contains(contains('small fixed file'))),
    'the whole file, not packed': (wanted, contains(contains('is not the packed file'))),
    'packed and cut short': (gzipDeterministic(wanted).sublist(0, 60), contains(contains('Do not publish it.'))),
  };
  for (final MapEntry(key: name, value: place) in _places.entries) {
    for (final MapEntry(key: state, value: (bytes, expected)) in cases.entries) {
      test('$name: $state', () {
        final path = package(name, {'other/readme.txt': 'x'.codeUnits, place: ?bytes});
        expect(packageProblems(path, wanted), expected);
      });
    }
  }

  test('one old copy beside a right one is found', () {
    final path = package('web', {
      'b/1/assets/assets/instance/bundle.json': gzipDeterministic(wanted),
      'b/0/assets/assets/instance/bundle.json': gzipDeterministic(_bundle(11)),
    });
    expect(packageProblems(path, wanted), [contains('b/0/')]);
  });

  test('a package that is not there is no pass', () {
    expect(packageProblems('${folder.path}/no.apk', wanted), [contains('there is no such file or folder')]);
  });
}
