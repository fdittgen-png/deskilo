// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The file that sets up a new server, made from the folder supabase/: every migration in order, and every server function
// with its sources. The build of the app, the command line and the tests all make it here.
//
// The same sources give the same bytes on Linux, macOS and Windows: a text is read with its line ends made LF, a path is
// written with "/", and the order comes from the names, never from the file system.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'function_verify_jwt.dart';

export 'function_verify_jwt.dart';

/// Where the migrations stand, seen from the root of the repository.
const migrationsFolder = 'supabase/migrations';

/// Where the server functions stand, seen from the root of the repository.
const functionsFolder = 'supabase/functions';

/// The modules every function may import; they travel with each function.
const _sharedSlug = '_shared';

/// One file below supabase/ as the bundle takes it up: a path with "/" and a text with LF, whatever the checkout wrote.
class InstanceSource {
  /// Takes [path] as a system gave it and [bytes] as they lie on the disk.
  InstanceSource(String path, List<int> bytes)
    : path = path.replaceAll(r'\', '/'),
      text = utf8.decode(bytes).replaceAll('\r\n', '\n');

  /// The path from the root of the repository, with "/" on every system.
  final String path;

  /// What stands in the file, each line ended by LF alone.
  final String text;

  /// The last part of [path].
  String get name => path.substring(path.lastIndexOf('/') + 1);
}

/// The files and folders below supabase/ the bundle depends on.
class InstanceSourceList {
  /// Reads the names below [root], the root of the repository. A folder that is missing gives no name.
  factory InstanceSourceList.of(String root) {
    final files = <String>[];
    final folders = <String>[];
    final base = root.replaceFirst(RegExp(r'[/\\]$'), '');
    String relative(FileSystemEntity e) => e.path.substring(base.length + 1).replaceAll(r'\', '/');

    final migrations = Directory('$base/$migrationsFolder');
    if (migrations.existsSync()) {
      folders.add(migrationsFolder);
      files.addAll(migrations.listSync().whereType<File>().map(relative).where((p) => p.endsWith('.sql')));
    }
    final functions = Directory('$base/$functionsFolder');
    if (functions.existsSync()) {
      folders.add(functionsFolder);
      for (final entry in functions.listSync(recursive: true, followLinks: false)) {
        final path = relative(entry);
        // What a system leaves behind, such as .DS_Store, is no source.
        if (path.split('/').any((part) => part.startsWith('.'))) continue;
        if (entry is Directory) folders.add(path);
        // A file beside the functions belongs to none of them, and the tests of a function never deploy.
        if (entry is File && path.split('/').length > 3 && !path.endsWith('_test.ts')) files.add(path);
      }
    }
    return InstanceSourceList._(files..sort(), folders..sort());
  }

  const InstanceSourceList._(this.files, this.folders);

  /// The files whose text goes into the bundle, from the root of the repository.
  final List<String> files;

  /// The folders that were listed. A new file changes one of them and no file that was known before.
  final List<String> folders;

  /// Reads every one of [files] below [root].
  List<InstanceSource> read(String root) => [
    for (final path in files) InstanceSource(path, File('$root/$path').readAsBytesSync()),
  ];
}

/// The bundle made of [sources], in whatever order they come.
///
/// The deploy endpoint resolves an import against the paths that were uploaded. So every function carries its own files
/// under `<slug>/` and the shared modules under `_shared/`, the layout the Supabase command line uploads.
Map<String, Object?> instanceBundleOf(Iterable<InstanceSource> sources) {
  final ordered = [...sources]..sort((a, b) => a.path.compareTo(b.path));
  final bySlug = <String, List<Map<String, String>>>{};
  for (final source in ordered) {
    if (!source.path.startsWith('$functionsFolder/')) continue;
    final name = source.path.substring(functionsFolder.length + 1);
    (bySlug[name.split('/').first] ??= []).add({'name': name, 'content': source.text});
  }
  final shared = bySlug.remove(_sharedSlug) ?? const [];
  return {
    'schema': [
      for (final source in ordered)
        if (source.path.startsWith('$migrationsFolder/')) {'name': source.name, 'sql': source.text},
    ],
    'functions': [
      // The slugs alone decide the order: by whole path, "pay-now/" would come before "pay/".
      for (final slug in bySlug.keys.toList()..sort())
        if (bySlug[slug]!.any((f) => f['name'] == '$slug/index.ts'))
          {
            'slug': slug,
            'verifyJwt': functionVerifyJwt[slug] ?? true,
            'files': [...bySlug[slug]!, ...shared],
          },
    ],
  };
}

/// The bundle, made from the repository at [root].
Map<String, Object?> buildInstanceBundle(String root) => instanceBundleOf(InstanceSourceList.of(root).read(root));

/// [bundle] as the bytes the app carries, before they are packed: JSON with one space of indent and a line end.
///
/// Written in large pieces: this runs beside the compiler in every build, and fifty million bytes gathered from small ones
/// take more than a gigabyte.
Uint8List instanceBundleBytes(Map<String, Object?> bundle) {
  final bytes = BytesBuilder(copy: false);
  JsonUtf8Encoder(' ', null, 1 << 20).startChunkedConversion(ByteConversionSink.withCallback(bytes.add))
    ..add(bundle)
    ..close();
  bytes.addByte(0x0a);
  return bytes.takeBytes();
}

/// [bundle] as text, for a reader that wants a string.
String encodeInstanceBundle(Map<String, Object?> bundle) => const JsonEncoder.withIndent(' ').convert(bundle);
