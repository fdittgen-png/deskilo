// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Does a finished package of the app carry the file that sets up a server, made from these sources? Every job that hands an
// app to people asks this before it uploads anything.
//
// Usage, from the root of the repository the package was built from:
//   dart run tool/check_packaged_bundle.dart <package> [<package> ...]
//
// A package is an .apk, .aab or .ipa file, or a folder: a macOS .app, the release folder of Windows, build/web. An installer
// that cannot be opened here (.dmg, .msi) is checked through the folder it is packed from.
//
// Exit: 0 every package is right, 1 one of them is not, 64 wrong use.
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:deskilo_asset_gzip/instance_bundle_source.dart';
import 'package:deskilo_asset_gzip/instance_bundle_transformer.dart';

/// One copy of the file inside a package: where it stands and its bytes as they are there.
typedef PackagedBundle = ({String place, Uint8List bytes});

/// The path of the file in every package ends like this, whatever the platform puts before it.
const _place = '/$instanceBundleAsset';

/// Checks every package named in [args] against the sources of the working folder.
void main(List<String> args) {
  if (args.isEmpty || args.any((a) => a.startsWith('-'))) {
    stderr.writeln('usage: dart run tool/check_packaged_bundle.dart <package file or folder> ...');
    exitCode = 64;
    return;
  }
  final wanted = instanceBundleBytes(buildInstanceBundle('.'));
  for (final package in args) {
    final problems = packageProblems(package, wanted);
    if (problems.isEmpty) {
      stdout.writeln('$package: the file that sets up a server is the one of these sources '
          '(newest migration ${newestMigration(wanted)}, sha256 ${sha256.convert(wanted)}).');
    } else {
      problems.forEach(stderr.writeln);
      exitCode = 1;
    }
  }
}

/// What is wrong with [package], one sentence each; empty when every copy in it holds [wanted], the unpacked bytes.
List<String> packageProblems(String package, List<int> wanted) {
  if (FileSystemEntity.typeSync(package) == FileSystemEntityType.notFound) {
    return ['$package: there is no such file or folder. Nothing may be uploaded that was not checked.'];
  }
  final found = packagedBundles(package);
  if (found.isEmpty) {
    return ['$package: holds no $instanceBundleAsset, so this app cannot set up a server. Do not publish it.'];
  }
  return [
    for (final bundle in found)
      if (_problem(bundle.bytes, wanted) case final problem?) '$package: ${bundle.place} $problem Do not publish it.',
  ];
}

/// Every copy of the file in [package], a folder or an archive.
List<PackagedBundle> packagedBundles(String package) {
  if (FileSystemEntity.isDirectorySync(package)) {
    return [
      for (final entry in Directory(package).listSync(recursive: true, followLinks: false))
        if (entry is File && entry.path.replaceAll(r'\', '/').endsWith(_place))
          (place: entry.path.substring(package.length), bytes: entry.readAsBytesSync()),
    ];
  }
  final input = InputFileStream(package);
  try {
    return [
      for (final file in ZipDecoder().decodeStream(input).files)
        if (file.isFile && file.name.endsWith(_place)) (place: file.name, bytes: file.content),
    ];
  } finally {
    input.closeSync();
  }
}

/// Why [packed] is not the packed form of [wanted], or null when it is.
String? _problem(Uint8List packed, List<int> wanted) {
  if (packed.length < 2 || packed[0] != 0x1f || packed[1] != 0x8b) {
    return isInstanceBundlePlaceholder(String.fromCharCodes(packed))
        ? 'is the small fixed file of the repository: the build left out the step that makes the real one.'
        : 'is not the packed file the build makes.';
  }
  final List<int> content;
  try {
    content = gzip.decode(packed);
  } on FormatException {
    return 'cannot be unpacked.';
  }
  if (sha256.convert(content) == sha256.convert(wanted)) return null;
  return 'was made from other sources: its newest migration is ${newestMigration(content)}, '
      'the one of these sources is ${newestMigration(wanted)}.';
}

/// The number of the newest migration in the bytes of a bundle, for a sentence; "unknown" when they hold none.
///
/// Read from the text, because the whole file is fifty million bytes and only one name is wanted.
String newestMigration(List<int> content) {
  final names = RegExp(r'^   "name": "(\d+)_[^"/]*\.sql"', multiLine: true).allMatches(String.fromCharCodes(content));
  return names.isEmpty ? 'unknown' : names.last[1]!;
}
