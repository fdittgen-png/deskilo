// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which test files may share one compiled entrypoint, and the entrypoints.
//
// Every test file compiles and starts in its own process: about 166
// core-minutes of loading against 236 of tests in one quality run. A bundle
// imports several files and runs each one's `main` under a group named by its
// path, so it compiles and starts once. The group name is what maps every
// result back to its file (stream.dart).
//
// A file stays alone when sharing an isolate with other files could change
// what it proves. The scan is conservative, by text: a file that matches
// any rule below runs unbundled, and the generator names it with the reason.
import 'dart:io';

/// Why [path] (repository-relative, content [source]) must run alone, or
/// null when it may be bundled. [configDirs] are the directories under test/
/// that hold their own flutter_test_config.dart (test/ itself excluded).
String? unbundleableReason(
  String path,
  String source, {
  Iterable<String> configDirs = const [],
}) {
  for (final dir in configDirs) {
    if (path.startsWith('$dir/')) {
      return 'its folder has its own flutter_test_config.dart ($dir)';
    }
  }
  if (_libraryAnnotation.hasMatch(source)) {
    return 'a library annotation (@TestOn, @Tags, @Timeout, @Skip, '
        '@OnPlatform or @Retry) scopes the whole file';
  }
  if (_tags.hasMatch(source)) return 'it names tags';
  if (source.contains('HttpOverrides.global')) {
    return 'it sets HttpOverrides.global';
  }
  if (source.contains('LeakTesting.enable()')) {
    // #4974: it cannot be switched off, so every later file of the bundle is
    // leak-tracked and its leaks are reported in this file's tearDownAll
    return 'it enables leak tracking for the whole isolate';
  }
  // A widget test earlier in the same isolate installs the test binding,
  // which answers every real HttpClient request with 400 (#4974).
  if (source.contains('HttpServer.bind')) {
    return 'it serves and calls real HTTP, which a test binding answers with 400';
  }
  if (_binding.hasMatch(source)) {
    return 'it installs a test binding other than the default one';
  }
  if (_golden.hasMatch(source)) {
    return 'its goldens resolve against its own location';
  }
  if (source.contains('loadRealFonts') || source.contains('FontLoader(') || _sheetFontsAlways.hasMatch(source)) {
    // real fonts stay loaded in the engine for the rest of the isolate: every later file of the bundle measures its
    // text with them and lays out differently (desk_filter_line at 1100 px after desk_booking_chip; desk_guards'
    // stretched sentence on one line after desk_guard_till, which loads them through loadSheetFonts(always: true); the
    // search of My places in the open after personal_first_visit, which has a FontLoader of its own)
    return 'it loads real fonts for the whole isolate';
  }
  if (_timeZones.hasMatch(source)) {
    return 'it loads the process-wide time-zone database';
  }
  if (source.contains('Platform.script') || source.contains('// @dart=')) {
    return 'it reads its own script location or pins a language version';
  }
  if (!_syncMain.hasMatch(source) || _asyncMain.hasMatch(source)) {
    return 'its main is not a synchronous main() a group can run';
  }
  final global = _globalInSetUpAll(source);
  if (global != null) return 'its setUpAll sets a global ($global)';
  return null;
}

final _libraryAnnotation = RegExp(
  r'^@(TestOn|Tags|Timeout|Skip|OnPlatform|Retry)\b',
  multiLine: true,
);
final _tags = RegExp(r'''\btags:\s*[\['"]''');
final _sheetFontsAlways = RegExp(r'\bloadSheetFonts\(\s*always:\s*true');
final _binding = RegExp(
  r'\b(LiveTestWidgetsFlutterBinding|IntegrationTestWidgetsFlutterBinding|'
  r'AutomatedTestWidgetsFlutterBinding)\b',
);
final _timeZones = RegExp(r'\b(initializeTimeZones|setLocalLocation)\(');
final _golden = RegExp(r'\b(matchesGoldenFile|goldenFileComparator)\b');
final _syncMain = RegExp(r'^void main\(\)\s*(\{|=>)', multiLine: true);
final _asyncMain = RegExp(r'^\S.*\bmain\(\)\s*async\b', multiLine: true);

/// A static field assignment (`Type.field = …`, `Type.instance.x = …`) in
/// the first lines of a `setUpAll`: it outlives the file in a shared isolate.
final _staticAssignment = RegExp(r'\b[A-Z]\w*(\.\w+)+\s*=(?![=>])');

String? _globalInSetUpAll(String source) {
  final lines = source.split('\n');
  for (var i = 0; i < lines.length; i++) {
    if (!lines[i].contains('setUpAll(')) continue;
    final end = i + 8 < lines.length ? i + 8 : lines.length;
    for (var j = i; j < end; j++) {
      final m = _staticAssignment.firstMatch(lines[j]);
      if (m != null) return m.group(0)!.replaceAll(RegExp(r'\s*=$'), '');
      if (j > i && lines[j].contains('});')) break;
    }
  }
  return null;
}

/// Directories under test/ (not test/ itself) holding a flutter_test_config.dart.
List<String> configDirs({String root = '.'}) {
  final base = Directory('$root/test');
  if (!base.existsSync()) return const [];
  return [
    for (final e in base.listSync(recursive: true, followLinks: false))
      if (e is File && e.path.endsWith('/flutter_test_config.dart'))
        _rel(e.parent.path, root),
  ].where((d) => d != 'test').toList()..sort();
}

String _rel(String path, String root) {
  var rel = path.startsWith(root) ? path.substring(root.length) : path;
  while (rel.startsWith('/')) {
    rel = rel.substring(1);
  }
  return rel.startsWith('./') ? rel.substring(2) : rel;
}

/// [files] cut into at most [count] contiguous runs of similar [weight]
/// (the order is kept: neighbours share imports and compile together).
List<List<String>> chunk(
  List<String> files,
  int count,
  int Function(String) weight,
) {
  if (files.isEmpty || count < 1) return const [];
  final n = count > files.length ? files.length : count;
  final total = files.fold<int>(0, (s, f) => s + weight(f));
  final out = <List<String>>[];
  var current = <String>[];
  var acc = 0;
  for (var i = 0; i < files.length; i++) {
    current.add(files[i]);
    acc += weight(files[i]);
    final left = files.length - i - 1;
    final bundlesLeft = n - out.length - 1;
    final due = total * (out.length + 1) / n;
    if (bundlesLeft > 0 && (acc >= due || left == bundlesLeft)) {
      out.add(current);
      current = <String>[];
    }
  }
  if (current.isNotEmpty) out.add(current);
  return out;
}

/// A file declares its tests before any test runs. Alone, nothing has
/// installed the test binding by then; in a bundle, an earlier file's
/// testWidgets has, and with it the binding's HTTP overrides: a client a
/// group builds at declaration time would then fail to load. Each file
/// declares under the platform's own HTTP behaviour, as it does alone (the
/// tests themselves run later, in the runner's zones, unchanged).
const _aloneSource = r'''
class _PlatformHttp extends io.HttpOverrides {}

/// The preferences store the bundle started with: a file alone starts with it (no mock, so a read fails and stays in
/// memory), whatever an earlier file of the bundle installed.
final SharedPreferencesStorePlatform _prefsAtStart = SharedPreferencesStorePlatform.instance;

/// Whether a push shows in the router's location, as the bundle started: the app's router turns it on for the whole
/// process (#3065), so a file that builds it leaves every later router reporting the pushed route.
final bool _urlReflectsAtStart = GoRouter.optionURLReflectsImperativeAPIs;

/// [file]'s tests, declared as alone: under the platform's own HTTP, and after it the process state a file may change
/// (the view, the stored preferences, the workspace clock and hours, the time-zone database) put back as a file starts
/// with it, so the next file of the bundle starts as it would alone. What a file left changed is named as that file's.
void _alone(String file, void Function() declare) {
  _prefsAtStart; // read before any file can install a mock
  _urlReflectsAtStart; // and before any file builds the app's router
  io.HttpOverrides.runWithHttpOverrides(declare, _PlatformHttp());
  tearDownAll(() => _putBack(file));
}

/// Puts back the process state [file] may have changed and prints, as [file]'s, what it found changed.
void _putBack(String file) {
  final left = <String>[
    if (WorkspaceTime.installedName != null) 'the workspace time zone (${WorkspaceTime.installedName})',
    if (WorkHours.current != WorkHours.defaults) 'the work hours',
    if (!identical(SharedPreferencesStorePlatform.instance, _prefsAtStart)) 'the stored preferences',
    if (GoRouter.optionURLReflectsImperativeAPIs != _urlReflectsAtStart) 'the router option that shows a push in the location',
    if (BindingBase.debugBindingType() != null) ..._viewLeft(),
    ..._timeZonesLeft(),
  ];
  GoRouter.optionURLReflectsImperativeAPIs = _urlReflectsAtStart;
  WorkspaceTime.reset();
  WorkHours.reset();
  SharedPreferencesStorePlatform.instance = _prefsAtStart;
  SharedPreferences.resetStatic();
  if (left.isNotEmpty) {
    // ignore: avoid_print -- the bundle names the file that leaves state behind; the next file starts clean anyway
    print('BUNDLE STATE: $file leaves ${left.join(', ')} changed: reset it in its tearDown');
  }
}

/// The process-wide time-zone database a file left smaller than the complete one, put back complete. The app loads
/// the complete database, link names such as UTC included; a file that loads a smaller one, itself or through the code
/// it calls, would leave every later file of the bundle without those names, which a file alone never meets. An empty
/// database is left as it is: a file alone starts with it.
List<String> _timeZonesLeft() {
  final before = tz.timeZoneDatabase.locations.length;
  if (before == 0) return const [];
  // Reloading costs a few milliseconds; it is the one way to learn the complete count without a second database.
  tzdata.initializeTimeZones();
  final complete = tz.timeZoneDatabase.locations.length;
  return [if (before != complete) 'the time-zone database ($before of $complete zones)'];
}

/// The test view's size and pixel ratio a file left set, put back.
List<String> _viewLeft() {
  final binding = TestWidgetsFlutterBinding.instance;
  final view = binding.platformDispatcher.implicitView;
  if (view is! TestFlutterView) return const [];
  final size = view.physicalSize;
  final ratio = view.devicePixelRatio;
  view.reset();
  return [
    if (view.physicalSize != size) 'the view size',
    if (view.devicePixelRatio != ratio) 'the device pixel ratio',
  ];
}''';

/// The entrypoint that runs [files] (repository-relative, under test/),
/// written to [bundlePath] (repository-relative, outside test/ so that no
/// check of the test tree ever sees it). A file under test/ runs inside
/// test/flutter_test_config.dart; an entrypoint outside test/ does not, so
/// it calls that [config] (repository-relative) itself, once for its files.
String bundleSource(String bundlePath, List<String> files, {String? config}) {
  final up = '../' * (bundlePath.split('/').length - 1);
  final b = StringBuffer()
    ..writeln('// SPDX-License-Identifier: AGPL-3.0-or-later')
    ..writeln(
      '// GENERATED by tool/test_bundles.dart: never edit, never commit.',
    )
    ..writeln("import 'dart:io' as io;")
    ..writeln()
    ..writeln("import 'package:deskilo/core/time/work_hours.dart';")
    ..writeln("import 'package:deskilo/core/time/workspace_time.dart';")
    ..writeln("import 'package:flutter/foundation.dart' show BindingBase;")
    ..writeln("import 'package:flutter_test/flutter_test.dart';")
    ..writeln("import 'package:go_router/go_router.dart' show GoRouter;")
    ..writeln("import 'package:shared_preferences/shared_preferences.dart';")
    ..writeln(
      "import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';",
    )
    ..writeln("import 'package:timezone/data/latest_all.dart' as tzdata;")
    ..writeln("import 'package:timezone/timezone.dart' as tz;")
    ..writeln();
  if (config != null) b.writeln("import '$up$config' as config;");
  for (var i = 0; i < files.length; i++) {
    b.writeln("import '$up${files[i]}' as t$i;");
  }
  b
    ..writeln()
    ..writeln(
      config == null
          ? 'void main() {'
          : 'Future<void> main() => config.testExecutable(() {',
    );
  for (var i = 0; i < files.length; i++) {
    b.writeln("  group('${files[i]}', () => _alone('${files[i]}', t$i.main));");
  }
  b
    ..writeln(config == null ? '}' : '});')
    ..writeln()
    ..writeln(_aloneSource);
  return b.toString();
}
