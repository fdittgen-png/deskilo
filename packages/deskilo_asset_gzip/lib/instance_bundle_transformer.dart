// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the build of the app does with assets/instance/bundle.json: the repository holds a small fixed file there, and the
// app gets the packed bundle made from supabase/. Every doubt ends the build, so that no app leaves it without the file
// that sets up a server or with an old one.
import 'dart:convert';
import 'dart:io';

import 'deskilo_asset_gzip.dart';
import 'instance_bundle_source.dart';

/// Where the small file stands, and where the app reads the bundle.
const instanceBundleAsset = 'assets/instance/bundle.json';

/// Where the app says which migration it was built against.
const schemaCompatibilityFile = 'lib/core/instance/schema_compatibility.dart';

/// All that may stand at [instanceBundleAsset] in the repository.
const instanceBundlePlaceholder = '''
{
 "placeholder": "instance-bundle",
 "about": "Not the file that sets up a server. Each build of the app makes that file from supabase/ and puts it here.",
 "look": "dart run tool/build_instance.dart writes it to build/instance/bundle.json for reading."
}
''';

/// A state of the sources no app may be built from; [message] says what to do about it.
class InstanceBundleProblem implements Exception {
  const InstanceBundleProblem(this.message);

  /// What is wrong and what puts it right, for the person who builds.
  final String message;

  @override
  String toString() => message;
}

/// Whether [text] is the small fixed file. A checkout on Windows may have written CRLF.
bool isInstanceBundlePlaceholder(String text) =>
    text.replaceAll('\r\n', '\n') == instanceBundlePlaceholder;

/// The number at the head of a migration's file name, or null when it has none.
int? migrationNumber(String fileName) => int.tryParse(fileName.split('_').first);

/// Throws an [InstanceBundleProblem] unless the sources in [list] below [root] make a bundle this app can use.
void checkInstanceSources(String root, InstanceSourceList list) {
  final migrations = [for (final f in list.files) if (f.startsWith('$migrationsFolder/')) f.split('/').last];
  if (migrations.isEmpty) {
    throw const InstanceBundleProblem(
      '$migrationsFolder is missing or holds no migration, so the app could not set up a server. '
      'Build from a complete checkout of the repository.',
    );
  }
  if (!list.files.any((f) => f.startsWith('$functionsFolder/') && f.split('/').length == 4 && f.endsWith('/index.ts'))) {
    throw const InstanceBundleProblem(
      '$functionsFolder is missing or holds no server function, so the app could not set up a server. '
      'Build from a complete checkout of the repository.',
    );
  }
  final file = File('$root/$schemaCompatibilityFile');
  final wanted = file.existsSync()
      ? RegExp(r'^const int requiredSchemaVersion = (\d+);', multiLine: true).firstMatch(file.readAsStringSync())
      : null;
  if (wanted == null) {
    throw const InstanceBundleProblem(
      '$schemaCompatibilityFile does not say "const int requiredSchemaVersion = <number>;", so nobody can tell whether '
      'the migrations fit the app. Put the line back.',
    );
  }
  if (migrationNumber(migrations.last) != int.parse(wanted[1]!)) {
    throw InstanceBundleProblem(
      'The newest migration is ${migrations.last}, but the app asks for ${wanted[1]} (requiredSchemaVersion in '
      '$schemaCompatibilityFile). Set requiredSchemaVersion to the number of the newest migration, or fetch the '
      'migration that is missing.',
    );
  }
}

/// Writes the packed bundle of the repository at [root] to [output], and beside it the list of all it was made from.
///
/// [input] is what the repository holds at [instanceBundleAsset]: the small file and nothing else.
void transformInstanceBundle({required String root, required String input, required String output}) {
  if (!isInstanceBundlePlaceholder(utf8.decode(File(input).readAsBytesSync(), allowMalformed: true))) {
    throw const InstanceBundleProblem(
      '$instanceBundleAsset holds something else than the small fixed file. The build makes the bundle from supabase/ '
      'itself. Put the small file back with: dart run tool/build_instance.dart',
    );
  }
  final list = InstanceSourceList.of(root);
  checkInstanceSources(root, list);
  File(output).writeAsBytesSync(gzipDeterministic(instanceBundleBytes(instanceBundleOf(list.read(root)))));
  File('$output.d').writeAsStringSync(
    depfileOf(output, [
      for (final path in [...list.files, schemaCompatibilityFile, ...list.folders]) '$root/$path',
    ]),
  );
}

/// The list Flutter reads to know what [output] was made from, in the syntax of make.
///
/// Folders stand in it on purpose. Flutter looks for a file under each name, finds none under the name of a folder, and
/// makes the assets again in every build. That is what a new migration or a new file of a function needs: the build before
/// it could not name it.
String depfileOf(String output, Iterable<String> inputs) {
  String escaped(String path) => path.replaceAll(r'\', '/').replaceAll(' ', r'\ ');
  return '${escaped(output)}: ${inputs.map(escaped).join(' ')}';
}
