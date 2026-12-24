// SPDX-License-Identifier: AGPL-3.0-or-later
// A complete, versioned offline snapshot of the browser build, not a list
// guessed from what the current browser happened to fetch.
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';

/// The folder a build lies in when the site keeps several side by side.
final _buildFolder = RegExp(r'^b/[0-9a-f]{40}/');

/// The program and the parts it loads later, without what is there for a
/// debugger. A screen can be such a part, the recorder with its workbench is
/// one: without them the copy opens and then stops.
final _program = RegExp(r'^main\.dart\.js(_\d+\.part\.js)?$');

/// Whether the offline copy needs the file at [path]. In a site whose build
/// lies in a [folder] of its own, the assets at the root are copies for the
/// pages beside the app, and the app never asks for them.
bool _needed(String path, String folder) {
  if (path.startsWith('icons/') || const {
    // boot_status.js takes the box "Opening DesKilo" off the page.
    'index.html', 'boot_status.js', 'flutter_bootstrap.js', 'flutter.js',
    'manifest.json', 'favicon.png', 'version.json',
  }.contains(path)) {
    return true;
  }
  if (!path.startsWith(folder)) return false;
  final own = path.substring(folder.length);
  return own.startsWith('assets/') || own.startsWith('canvaskit/') ||
      _program.hasMatch(own) || own == 'version.json';
}

/// Writes the manifest of the build in the folder [args] names.
void main(List<String> args) {
  final root = Directory(args.isEmpty ? 'build/web' : args.single);
  final entries = <Map<String, String>>[];
  final files = {
    for (final file in root.listSync(recursive: true).whereType<File>())
      file.path.substring(root.path.length + 1).replaceAll('\\', '/'): file,
  };
  final folders = {for (final path in files.keys) ?_buildFolder.stringMatch(path)};
  if (folders.length > 1) {
    throw StateError('One build at a time: found ${folders.join(' and ')}');
  }
  final folder = folders.firstOrNull ?? '';
  for (final MapEntry(key: path, value: file) in files.entries) {
    if (!_needed(path, folder)) continue;
    entries.add({'path': path, 'sha256': sha256.convert(file.readAsBytesSync()).toString()});
  }
  if (!entries.any((e) => e['path'] == '${folder}main.dart.js') ||
      !entries.any((e) => e['path']!.endsWith('canvaskit.wasm'))) {
    throw StateError('Build the JavaScript app with local web resources first');
  }
  entries.sort((a, b) => a['path']!.compareTo(b['path']!));
  final version = sha256.convert(utf8.encode(jsonEncode(entries))).toString();
  File('${root.path}/task_tool_manifest.json').writeAsStringSync(
    jsonEncode({'version': version, 'files': entries}));
  stdout.writeln('Verified offline manifest: ${entries.length} files, $version');
}
