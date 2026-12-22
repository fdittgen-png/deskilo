// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3734 — the one way a test starts a repository tool as a process:
// `dart <file>`, never `dart run`. `dart run` first checks the package
// resolution and runs the build hooks under `.dart_tool`; two shards doing
// that at the same moment collide (exit 254, "File not formatted as yaml"),
// and the tool never runs. `dart <file>` uses the resolution already there.
// `test/lint/tool_process_test.dart` refuses `dart run tool/` elsewhere.
//
// A start from the source compiles the tool every time, which is nearly all of
// a small tool's time. So the second start of a repository tool in one test
// process compiles it once into a snapshot, and every later start uses that.
import 'dart:io';

/// The tool's absolute path, so a test may run it from a fixture directory.
String toolPath(String tool) =>
    File(tool).isAbsolute ? tool : '${Directory.current.path}/$tool';

/// Runs `dart <tool> <args>` and waits for it.
ProcessResult runToolSync(
  String tool,
  List<String> args, {
  String? workingDirectory,
  Map<String, String>? environment,
}) => Process.runSync(
  'dart',
  [_program(tool), ...args],
  workingDirectory: workingDirectory,
  environment: environment,
);

/// The asynchronous form of [runToolSync].
Future<ProcessResult> runTool(
  String tool,
  List<String> args, {
  String? workingDirectory,
  Map<String, String>? environment,
}) => Process.run(
  'dart',
  [_program(tool), ...args],
  workingDirectory: workingDirectory,
  environment: environment,
);

/// What to start for each tool path started before: its snapshot.
final _snapshots = <String, String>{};
final _started = <String>{};

/// The file `dart` is given for [tool]: its source the first time, its
/// snapshot from then on. A path a test made itself is always the source,
/// because the test may change it between two starts.
String _program(String tool) {
  final source = toolPath(tool);
  if (File(tool).isAbsolute || _started.add(source)) return source;
  return _snapshots[source] ??= _compiled(source);
}

/// The snapshot of [source] in the temporary folder, or [source] itself when
/// it does not compile: the start then says why.
String _compiled(String source) {
  final folder = Directory('${Directory.systemTemp.path}/deskilo_test_tools')
    ..createSync(recursive: true);
  // Snapshots of processes long gone; one still in use is minutes old. The age
  // is counted from a file written now: the clock that dated the others.
  final stamp = File('${folder.path}/$pid.stamp')..writeAsStringSync('');
  final old = stamp.lastModifiedSync().subtract(const Duration(hours: 3));
  for (final f in folder.listSync().whereType<File>()) {
    try {
      if (f.lastModifiedSync().isBefore(old)) f.deleteSync();
    } on FileSystemException {
      // Another test process deleted it first.
    }
  }
  final name = source.split('/').last;
  final out = '${folder.path}/$pid-${_snapshots.length}-$name.dill';
  final r = Process.runSync('dart', ['compile', 'kernel', source, '-o', out]);
  return r.exitCode == 0 && File(out).existsSync() ? out : source;
}
