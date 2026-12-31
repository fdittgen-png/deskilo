// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The ONE definition of "hand-written source" for the lint suite.
//
// Eight lint tests each hand-rolled the same directory walk, and the
// copies had already diverged: two forgot to exclude generated
// `.g.dart`/`.freezed.dart` files, two others forgot `lib/l10n/` — so the
// suite disagreed with itself about what counts as source. The next
// generated suffix (a build_runner mock, a `.gr.dart`) would have needed
// eight edits and gotten fewer.
//
// Per-rule policy stays per-test: exempt lists, baselines and patterns
// belong next to the rule they serve. Only the mechanics live here.

import 'dart:io';

import '../../tool/lib_roots.dart';

/// True for files produced by codegen — never hand-edited, never linted.
bool isGenerated(String path) =>
    path.replaceAll('\\', '/').contains('/.dart_tool/') ||
    path.endsWith('.g.dart') ||
    path.endsWith('.freezed.dart') ||
    path.contains('lib/l10n/');

/// Every hand-written `.dart` file under [root] ([roots] for several).
Iterable<File> handWrittenDartFiles(String root) =>
    Directory(root)
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => !isGenerated(f.path));

Iterable<File> handWrittenDartFilesIn(List<String> roots) =>
    roots.expand(handWrittenDartFiles);

/// #5858 -- every hand-written `.dart` file of the app: `lib/` and the `lib/`
/// of each package under `packages/`. What a rule of the project reads; one
/// that reads `lib/` alone says why in `rules_read_packages_test.dart`.
Iterable<File> appAndPackageFiles() =>
    handWrittenDartFilesIn(['lib', ...packageLibRoots()]);

/// The `.sql` files directly under [root] (migrations, database tests),
/// sorted by path so a lint reads them in numbered order. [recursive]
/// descends. One definition of "the SQL of this repository" (#2604).
List<File> sqlFiles(String root, {bool recursive = false}) =>
    _filesWithExtension(root, '.sql', recursive: recursive);

/// The `.md` files under [root] (guides, decisions, docs), sorted.
List<File> markdownFiles(String root, {bool recursive = true}) =>
    _filesWithExtension(root, '.md', recursive: recursive);

/// The files ending in [extension] under [root], sorted by path — the walk
/// behind [sqlFiles] and [markdownFiles], for the other kinds a lint reads
/// (workflows, JSON, ARB) with no generated-file exclusion (#2604).
List<File> filesWithExtension(String root, String extension,
        {bool recursive = false}) =>
    _filesWithExtension(root, extension, recursive: recursive);

List<File> _filesWithExtension(String root, String extension,
        {required bool recursive}) =>
    Directory(root)
        .listSync(recursive: recursive)
        .whereType<File>()
        .where((f) => f.path.endsWith(extension))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));

/// A directory by path: the one place a lint test builds a [Directory], so a
/// walk is always this file's (#2604).
Directory directoryAt(String path) => Directory(path);

/// An owned temporary root, created only by [createTemporaryFixture].
final class TemporaryFixture {
  TemporaryFixture._(this.directory) : _root = directory.resolveSymbolicLinksSync();
  final Directory directory;
  final String _root;
}

TemporaryFixture createTemporaryFixture(String prefix) {
  if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(prefix)) {
    throw ArgumentError.value(prefix, 'prefix');
  }
  return TemporaryFixture._(Directory.systemTemp.createTempSync(prefix));
}

/// A direct child of a root created by this API. Arbitrary directories,
/// nested names and symlink children are refused.
Directory temporaryFixtureDirectory(Object fixture, String name) {
  if (fixture is! TemporaryFixture) {
    throw ArgumentError.value(fixture, 'fixture', 'not an owned fixture');
  }
  if (name.isEmpty || name == '.' || name == '..' ||
      name.contains('/') || name.contains('\\')) {
    throw ArgumentError.value(name, 'name');
  }
  final root = fixture.directory.resolveSymbolicLinksSync();
  if (root != fixture._root || FileSystemEntity.typeSync(
          fixture.directory.path, followLinks: false) != FileSystemEntityType.directory) {
    throw ArgumentError.value(fixture, 'fixture', 'root was replaced');
  }
  final path = '$root/$name';
  if (FileSystemEntity.typeSync(path, followLinks: false) == FileSystemEntityType.link) {
    throw ArgumentError.value(name, 'name', 'symlink child');
  }
  return Directory(path);
}

/// The names of the directories directly under [root], sorted (#2604).
List<String> directoryNames(String root) => [
      for (final d in Directory(root).listSync().whereType<Directory>())
        d.uri.pathSegments.where((s) => s.isNotEmpty).last,
    ]..sort();

/// Reading a small text file of a lint (a baseline list), line by line.
abstract final class File2 {
  static List<String> lines(String path) => File(path).readAsLinesSync();
}

/// Scans [files] line by line and reports `path:line: content` for every
/// line where [matches] is true. Comment lines are skipped by default —
/// a comment explaining a rule is not a violation of it.
List<String> scanLines(
  Iterable<File> files,
  bool Function(String line) matches, {
  bool skipComments = true,
}) {
  final violations = <String>[];
  for (final file in files) {
    final lines = file.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (skipComments && line.startsWith('//')) continue;
      if (matches(line)) {
        // Print the line itself: a lint failure whose message does not
        // show the match costs more time than the rule saves.
        violations.add('${file.path}:${i + 1}: $line');
      }
    }
  }
  return violations;
}

/// #4746 -- the entries of an allowlist that went stale: a listed file that is
/// gone, or whose source no longer [stillNeeds] the entry (it no longer
/// contains what it was listed for). A stale entry is not harmless: it
/// silently exempts the next code written in that file. A list of files that
/// must stay clean passes no [stillNeeds]: its entries only have to exist.
List<String> staleEntries(
  Iterable<String> paths, [
  bool Function(String source)? stillNeeds,
]) => [
  for (final path in paths)
    if (!File(path).existsSync())
      '$path: gone, drop its entry'
    else if (stillNeeds != null && !stillNeeds(File(path).readAsStringSync()))
      '$path: no longer contains what it was listed for, drop its entry',
];

/// True when a line of [source] outside a `//` comment [matches]: what
/// [scanLines] counts, for one file's text.
bool inCode(String source, bool Function(String line) matches) => source
    .split('\n')
    .map((l) => l.trim())
    .any((l) => !l.startsWith('//') && matches(l));

/// The first [bytes] of [file] as text — for header checks. Reading the
/// whole file to inspect its first lines swept megabytes per lint run
/// while claiming to "read the first lines".
String headOf(File file, {int bytes = 512}) {
  final raf = file.openSync();
  try {
    return String.fromCharCodes(raf.readSync(bytes));
  } finally {
    raf.closeSync();
  }
}

/// Line count of [file] without materialising every line as a String —
/// a newline-byte scan, with the no-trailing-newline fixup that keeps it
/// equal to `readAsLinesSync().length`.
int lineCountOf(File file) {
  final bytes = file.readAsBytesSync();
  if (bytes.isEmpty) return 0;
  var count = 0;
  for (final b in bytes) {
    if (b == 0x0A) count++;
  }
  if (bytes.last != 0x0A) count++;
  return count;
}

/// #2386 — true for a `part of` file: its text belongs to its library,
/// which [readLibrary] reads whole.
bool isPartFile(File file) =>
    RegExp(r'^part of ', multiLine: true).hasMatch(headOf(file, bytes: 4096));

/// [file]'s text with the text of every part it names appended (#2386): a
/// screen split across part files is still one screen to a lint.
String readLibrary(File file) {
  final text = file.readAsStringSync();
  final parts = RegExp(r"^part '([^']+)';", multiLine: true).allMatches(text);
  return [
    text,
    for (final m in parts) File('${file.parent.path}/${m.group(1)}').readAsStringSync(),
  ].join('\n');
}

/// #5150 — each `.catchError(` handler of [content]: its 1-based line and the
/// text between the call's parentheses, found by bracket matching (a handler
/// is often several lines). [withComment] adds the comment lines directly
/// above the call's line, where a one-line tail carries its marker.
List<(int, String)> catchErrorHandlers(String content, {bool withComment = false}) {
  final out = <(int, String)>[];
  for (final m in RegExp(r'\.catchError\(').allMatches(content)) {
    var depth = 0;
    var end = content.length;
    for (var i = m.end - 1; i < content.length; i++) {
      if (content[i] == '(') depth++;
      if (content[i] == ')' && --depth == 0) {
        end = i;
        break;
      }
    }
    final line = '\n'.allMatches(content.substring(0, m.start)).length + 1;
    var text = content.substring(m.end, end);
    if (withComment) {
      final lines = content.substring(0, m.start).split('\n')..removeLast();
      final above = <String>[];
      for (var i = lines.length - 1; i >= 0 && lines[i].trimLeft().startsWith('//'); i--) {
        above.add(lines[i]);
      }
      text = '${above.reversed.join('\n')}\n$text';
    }
    out.add((line, text));
  }
  return out;
}
