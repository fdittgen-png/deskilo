// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5874 -- the lock files of what DesKilo ships, read into one list of parts. A lock file names every package with one version,
// the packages of the packages included.
//
// For the app and the firmware that version is what is built. The server fetches the libraries of its functions on the day of
// the delivery and knows no lock file: the version a source names is the one that runs, and what that library brings along can
// be newer than in the lock file, which holds what was tested.
//
// A file that cannot be read whole is an error, never a shorter list: a part that is missing here is a part nobody asks about.
// Only `dart:` is imported, so that the release train runs it with nothing but Dart.
import 'dart:convert';
import 'dart:io';

/// Where a part comes from. It decides how the part is named in the list and whether the database can be asked about it.
enum PartKind {
  /// pub.dev.
  pub,

  /// This repository.
  own,

  /// The Flutter that builds the app.
  sdk,
  npm,
  jsr,

  /// A component of the board's firmware.
  firmware,
}

/// One part, as the lock file at [lock] names it.
class Part {
  const Part(
    this.lock,
    this.kind,
    this.name,
    this.version, {
    this.sha256,
    this.sha512,
  });

  final String lock;
  final PartKind kind;
  final String name;
  final String version;

  /// The digest of the package's archive in hexadecimal digits, where the lock file has one.
  final String? sha256;
  final String? sha512;

  @override
  String toString() => '$lock: $name $version';
}

/// The lock files of what is shipped, each with what it belongs to and with its reader.
///
/// What the builds for Android, iOS and macOS add on their own side of a package has no lock file that is current ([noLock]).
const shippedLocks =
    <
      String,
      ({String what, List<Part> Function(String path, String text) read})
    >{
      'pubspec.lock': (what: 'the app and its packages', read: readPubspecLock),
      'supabase/functions/deno.lock': (
        what: 'the server functions',
        read: readDenoLock,
      ),
      'firmware/till/dependencies.lock': (
        what: 'the till board with an ESP32',
        read: readFirmwareLock,
      ),
      'firmware/till/dependencies.lock.esp32p4': (
        what: 'the till board with an ESP32-P4',
        read: readFirmwareLock,
      ),
    };

/// What ships and stands in no lock file, for the pages that say what the list does not hold.
const noLock =
    'what the builds for Android, iOS and macOS add on their own side of a package';

/// The lock files that stand in no list, each with what it is for. All but the first ship with nothing.
const otherLocks = <String, String>{
  'macos/Podfile.lock': 'the macOS side of packages. The build writes it anew, so this copy is not what ships',
  'Gemfile.lock': 'the program that sends the iOS app to Apple',
  'tool/devtools/package-lock.json': 'the export of sources for a reader',
  'tool/devtools/skills/pubspec.lock': 'the check of the written instructions',
  'tool/mcp_inspector/package-lock.json':
      'the client that tests the interface for assistants',
  'tool/web/package-lock.json':
      'the browser that walks through the app in the tests',
  'tool/widgetbook/pubspec.lock': 'the catalogue of the widgets',
};

/// Every part of what is shipped from the repository at [root], in the order of the lock files.
List<Part> readParts(String root) => [
  for (final MapEntry(key: path, value: lock) in shippedLocks.entries)
    ..._some(path, lock.read(path, File('$root/$path').readAsStringSync())),
];

List<Part> _some(String path, List<Part> parts) =>
    parts.isEmpty ? throw FormatException('$path names no part') : parts;

Never _unreadable(String path, String what) =>
    throw FormatException('$path: $what');

/// The lines between [name] and [next], the two keys at the edge that a lock file has around its parts: without the second, the
/// file ends too early.
List<String> _section(
  String path,
  String text,
  String name, {
  required String next,
}) {
  final lines = const LineSplitter().convert(text),
      start = lines.indexOf('$name:'),
      end = lines.indexOf('$next:', start + 1);
  if (start < 0 || end < 0) _unreadable(path, 'no "$name:" before "$next:"');
  return lines.sublist(start + 1, end);
}

/// The entries of [lines], each a name two spaces in, with its own lines below it. Any other line cannot be read.
Map<String, List<String>> _entries(String path, List<String> lines) {
  final entries = <String, List<String>>{};
  for (final line in lines) {
    if (line.isEmpty) continue;
    if (line.startsWith('   ')) {
      if (entries.isEmpty) _unreadable(path, 'cannot read "$line"');
      entries.values.last.add(line);
      continue;
    }
    final name = RegExp(r'^  ([^\s:]+):$').firstMatch(line)?[1];
    if (name == null || entries.containsKey(name)) {
      _unreadable(path, 'cannot read "$line"');
    }
    entries[name] = [];
  }
  return entries;
}

/// The value of [key] in [lines], written [indent] spaces in, without its quotes.
String? _value(List<String> lines, String key, {int indent = 4}) {
  final start = '${' ' * indent}$key:';
  for (final line in lines) {
    if (line.startsWith(start)) {
      return line
          .substring(start.length)
          .trim()
          .replaceAll(RegExp('^["\']|["\']\$'), '');
    }
  }
  return null;
}

/// `pubspec.lock` of Dart.
List<Part> readPubspecLock(String path, String text) => [
  for (final MapEntry(key: name, value: lines) in _entries(
    path,
    _section(path, text, 'packages', next: 'sdks'),
  ).entries)
    Part(
      path,
      switch (_value(lines, 'source')) {
        'hosted' => PartKind.pub,
        'path' => PartKind.own,
        'sdk' => PartKind.sdk,
        final other => _unreadable(path, '$name comes from "$other"'),
      },
      name,
      _value(lines, 'version') ?? _unreadable(path, '$name has no version'),
      sha256: _value(lines, 'sha256', indent: 6),
    ),
];

/// `dependencies.lock` of the firmware's component manager.
List<Part> readFirmwareLock(String path, String text) => [
  for (final MapEntry(key: name, value: lines) in _entries(
    path,
    _section(path, text, 'dependencies', next: 'direct_dependencies'),
  ).entries)
    Part(
      path,
      PartKind.firmware,
      name,
      _value(lines, 'version') ?? _unreadable(path, '$name has no version'),
    ),
];

/// `deno.lock`. A package that is there once for each set of its peers is one part.
List<Part> readDenoLock(String path, String text) {
  final lock = jsonDecode(text) as Map<String, Object?>;
  if (lock['version'] != '5') {
    _unreadable(path, 'version "${lock['version']}" of the format, not "5"');
  }
  if (lock.keys.toSet().difference(_denoSections) case final more
      when more.isNotEmpty) {
    _unreadable(path, '$more');
  }

  final parts = <String, Part>{};
  for (final (section, kind) in const [
    ('jsr', PartKind.jsr),
    ('npm', PartKind.npm),
  ]) {
    for (final MapEntry(key: entry, value: about)
        in (lock[section] as Map<String, Object?>? ?? const {}).entries) {
      final named = RegExp(r'^(@?[^@]+)@([^_]+)').firstMatch(entry);
      if (named == null) _unreadable(path, 'cannot read "$entry"');
      final integrity =
          (about! as Map<String, Object?>)['integrity'] as String?;
      parts['$section:${named[0]}'] = Part(
        path,
        kind,
        named[1]!,
        named[2]!,
        sha256: kind == PartKind.jsr ? integrity : null,
        sha512: switch (integrity) {
          final text? when text.startsWith('sha512-') => _hex(
            base64Decode(text.substring('sha512-'.length)),
          ),
          _ => null,
        },
      );
    }
  }
  return parts.values.toList();
}

/// What a `deno.lock` may hold. A section that is new here, such as sources loaded from an address, is read by nobody yet.
const _denoSections = {'version', 'specifiers', 'jsr', 'npm'};

String _hex(List<int> bytes) =>
    [for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0')].join();
