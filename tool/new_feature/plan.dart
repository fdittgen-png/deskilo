// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a new feature flag needs in the hand-written files, worked out as text before anything is written.
//
// The repository's own text is the source of truth, not the compiled registry: the command then runs the same over a
// copy, and a file whose shape changed is refused by name instead of being edited at a guess.
import 'dart:convert';
import 'dart:io';

import '../code_health_budgets.dart';
import 'when_off.dart';

const String featureDomain = 'lib/features/workspace/domain';
const String featureNamesPath = 'lib/features/workspace/presentation/feature_names.dart';
const String featureCopyPath = 'lib/features/workspace/presentation/feature_copy.dart';
const String workspaceFeatureTestPath = 'test/features/workspace/workspace_feature_test.dart';
const String featuresScreenTestPath = 'test/features/workspace/features_screen_test.dart';
const String setupStepTestPath = 'test/lint/setup_step_coverage_test.dart';
const String availabilityGoldenPath = 'test/parity/golden/forms_availability/feature_availability.txt';
const String schemaVersionPath = 'lib/core/instance/schema_compatibility.dart';
const String fragmentsDir = 'lib/l10n/_fragments';
const String migrationsPath = 'supabase/migrations';
const String _processPath = '$featureDomain/workspace_process.dart';

/// The languages of the app; the first one is the language the command is given.
const List<String> featureLocales = ['en', 'de', 'fr', 'es', 'it'];

/// Why the command stopped, in a sentence that names the argument or the file.
class NewFeatureRefusal implements Exception {
  const NewFeatureRefusal(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The feature as the command line describes it, before it is held against the repository.
class FeatureRequest {
  const FeatureRequest._(this.key, this._options, {required this.defaultOn});

  /// Reads the command line. Refuses an unknown, repeated or empty option, and a text the ARB files cannot carry.
  factory FeatureRequest.parse(List<String> args) {
    if (args.isEmpty || !RegExp(r'^[a-z][A-Za-z0-9]*$').hasMatch(args.first)) {
      throw NewFeatureRefusal('the first argument is the key in camelCase, not "${args.isEmpty ? '' : args.first}"');
    }
    final options = <String, String>{};
    var defaultOn = false;
    for (var i = 1; i < args.length; i++) {
      final option = args[i];
      if (option == '--default-on') {
        defaultOn = true;
      } else if (!_required.contains(option) && !_optional.contains(option)) {
        throw NewFeatureRefusal('unknown option $option');
      } else if (options.containsKey(option)) {
        throw NewFeatureRefusal('$option is given twice');
      } else if (i + 1 >= args.length || args[i + 1].trim().isEmpty) {
        throw NewFeatureRefusal('$option needs a value');
      } else {
        options[option] = args[++i].trim();
      }
    }
    for (final option in _required) {
      if (!options.containsKey(option)) throw NewFeatureRefusal('$option is missing');
    }
    for (final option in ['--name', '--description']) {
      // a brace opens a placeholder in an ARB message, and a line break would leave the comment written from the text
      if (options[option]!.contains(RegExp(r'[{}\n]'))) {
        throw NewFeatureRefusal('$option holds a brace or a line break, which a feature text cannot');
      }
    }
    return FeatureRequest._(args.first, options, defaultOn: defaultOn);
  }

  static const _required = ['--part', '--surface', '--process', '--level', '--name', '--description', '--when-off'];
  static const _optional = ['--requires', '--migration'];

  final String key;
  final Map<String, String> _options;

  /// Whether a new workspace starts with the feature.
  final bool defaultOn;

  String get part => _options['--part']!;
  String? get parent => _options['--requires'];
  String get surface => _options['--surface']!;
  String get process => _options['--process']!;
  String get level => _options['--level']!;
  String get name => _options['--name']!;
  String get description => _options['--description']!;

  /// What the switch does when it is off.
  WhenOffRequest get whenOff => WhenOffRequest.parse(_options['--when-off']!);

  /// The migration file the server's rows go to; null prints them instead.
  String? get migration => _options['--migration'];

  /// The number of [migration], which is also the schema the feature needs.
  int? get migrationNumber =>
      migration == null ? null : int.tryParse(migration!.split('/').last.split('_').first);

  /// The feature as Dart names it.
  String get reference => 'WorkspaceFeature.$key';

  /// The start of the feature's ARB keys, as every other flag spells them.
  String get arbKey => 'feature${key[0].toUpperCase()}${key.substring(1)}';

  /// The path of the feature's fragment in [locale].
  String fragment(String locale) {
    final snake = key.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');
    return '$fragmentsDir/${snake}_$locale.arb';
  }
}

/// The new text of every file one feature touches, held until all of them are known to be right.
class FeaturePlan {
  const FeaturePlan(this.request, this.root, this.texts);

  final FeatureRequest request;
  final String root;

  /// The new text of each file, by its path from [root].
  final Map<String, String> texts;

  /// Writes every file of the plan.
  void write() {
    for (final e in texts.entries) {
      File('$root/${e.key}')
        ..createSync(recursive: true)
        ..writeAsStringSync(e.value);
    }
  }
}

/// Works out the whole change for [request] over the repository at [root]. Writes nothing; throws a
/// [NewFeatureRefusal] naming the argument or the file that does not fit.
FeaturePlan planFeature(FeatureRequest request, String root) {
  final files = _Files(root);
  final part = '$featureDomain/feature_manifest_${request.part}.dart';
  _checkArguments(request, files, part);

  final reference = request.reference;
  final off = !request.defaultOn;
  files
    ..edit('$featureDomain/workspace_feature.dart', (text, path) => _addEnumValue(text, request.key, path))
    ..edit(part, (text, path) => _insert(text, ['FeatureManifest ='], '\n};', '\n${_manifestEntry(request)}', path))
    ..edit(
      featureNamesPath,
      (text, path) =>
          _insert(text, ['String featureName('], '\n};', '\n      $reference => l10n.${request.arbKey}Title,', path),
    )
    ..edit(
      featureCopyPath,
      (text, path) =>
          _insert(text, ['String featureDescription('], '\n};', '\n      $reference => l10n.${request.arbKey}Desc,', path),
    )
    ..edit(_whenOffFile(request, files), (text, path) {
      final line = '\n${request.whenOff.line(reference)}';
      return _insert(text, [RegExp(r'whenOff\w+ = \{').stringMatch(text) ?? 'whenOff'], '\n};', line, path);
    })
    ..edit(
      '$featureDomain/feature_lifecycle.dart',
      (text, path) => _insert(text, ['featureAssessments = {'], '\n};', '\n  $reference: _ownerBeta,', path),
    )
    ..edit(_processPath, (text, path) {
      final [process, subprocess] = request.process.split('/');
      return _insert(
        text,
        ["WorkspaceProcess('$process', [", "WorkspaceSubprocess('$subprocess', ["],
        '\n    ]),',
        '\n      $reference,',
        path,
      );
    })
    ..edit(_levelFile(request.level), (text, path) => _addToLevel(text, request, path))
    ..edit(availabilityGoldenPath, (text, path) => _availabilityRow(text, request.key, path))
    // Every flag starts as a plain switch: which setup step takes it in is a decision the command cannot make.
    ..edit(
      setupStepTestPath,
      (text, path) => _insert(
        text,
        ['_switches = <WorkspaceFeature>{'],
        '\n};',
        '\n  // ${request.name}: nothing to set up.\n  $reference,',
        path,
      ),
    );
  if (off) {
    files
      ..edit(workspaceFeatureTestPath, (text, path) {
        final listed = _insert(
          text,
          ['defaultOffFeatures = {'],
          '\n};',
          '\n  // ${request.name}: asked for.\n  $reference,',
          path,
        );
        return _insert(
          listed,
          ["test('a stored true override enables the default-OFF features '", 'resolveEnabledFeatures('],
          '\n    });',
          "\n      '${request.key}': true,",
          path,
        );
      })
      ..edit(featuresScreenTestPath, (text, path) => _countOneMore(text, request, path));
  }
  if (request.migrationNumber case final number?) {
    files.edit(schemaVersionPath, (text, path) => _raiseSchema(text, number, path));
  }
  for (final locale in featureLocales) {
    files.add(request.fragment(locale), _fragment(request, locale));
  }
  files.checkRoom();
  return FeaturePlan(request, root, files.changed);
}

/// The `process/subprocess` paths [text], the process registry, holds.
List<String> processPaths(String text) {
  final paths = <String>[];
  var process = '';
  for (final m in RegExp(r"Workspace(Process|Subprocess)\('(\w+)', \[").allMatches(text)) {
    if (m[1] == 'Process') {
      process = m[2]!;
    } else {
      paths.add('$process/${m[2]}');
    }
  }
  return paths;
}

/// The `process/level` paths under [root] that add features. A level that adds none is the process switched off.
List<String> levelPaths(String root) {
  const suffix = '_levels.dart';
  final files = Directory('$root/$featureDomain/levels')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith(suffix))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  return [
    for (final f in files)
      for (final m in RegExp(r"SetupLevel\(\s*'(\w+)',\s*features: \{(?!\})").allMatches(f.readAsStringSync()))
        '${f.path.split('/').last.replaceFirst(suffix, '')}/${m[1]}',
  ];
}

/// The file that holds the levels of a `process/level` path.
String _levelFile(String level) => '$featureDomain/levels/${level.split('/').first}_levels.dart';

/// The part of the table of what goes that takes [request]: the one of its parent, else the one of its surface.
String _whenOffFile(FeatureRequest request, _Files files) {
  if (request.parent case final parent?) {
    for (final f in Directory('${files.root}/$featureDomain').listSync().whereType<File>()) {
      final name = f.path.split('/').last;
      if (name.startsWith('feature_when_off_') && f.readAsStringSync().contains('WorkspaceFeature.$parent: ')) {
        return '$featureDomain/$name';
      }
    }
  }
  return '$featureDomain/feature_when_off_${whenOffPart(request.surface)}.dart';
}

/// Holds every argument of [request] against what the repository knows; [part] is the manifest file it names.
void _checkArguments(FeatureRequest request, _Files files, String part) {
  final list = files.read('$featureDomain/workspace_feature.dart');
  final features = _enumValues(list, 'WorkspaceFeature', '$featureDomain/workspace_feature.dart');
  if (features.contains(request.key)) {
    throw NewFeatureRefusal('${request.key} is already a feature');
  }
  for (final locale in featureLocales) {
    if (files.exists(request.fragment(locale))) {
      throw NewFeatureRefusal('${request.fragment(locale)} already exists');
    }
  }
  final parts = [
    for (final f in Directory('${files.root}/$featureDomain').listSync().whereType<File>())
      if (RegExp(r'feature_manifest_(\w+)\.dart$').firstMatch(f.path) case final m?)
        if (f.readAsStringSync().contains('FeatureManifest =')) m[1]!,
  ]..sort();
  request.whenOff;
  _oneOf('--part', request.part, parts);
  const entryPath = '$featureDomain/feature_manifest_entry.dart';
  _oneOf('--surface', request.surface, _enumValues(files.read(entryPath), 'FeatureSurface', entryPath));
  _oneOf('--process', request.process, processPaths(files.read(_processPath)));
  _oneOf('--level', request.level, levelPaths(files.root));
  if (request.parent case final parent?) {
    if (!features.contains(parent)) {
      throw NewFeatureRefusal('--requires $parent: no such feature');
    }
    if (request.defaultOn && _isOffByDefault(files, parts, parent)) {
      throw NewFeatureRefusal('--default-on under $parent, which is off by default: the feature could not be on');
    }
  }
  if (request.migration case final path?) _checkMigration(files, path, request.migrationNumber);
}

/// Refuses [value] of [option] unless it is one of [known], which the sentence lists.
void _oneOf(String option, String value, List<String> known) {
  if (known.contains(value)) return;
  throw NewFeatureRefusal('$option $value: not known. Known: ${known.join(', ')}');
}

/// Whether [feature], whose manifest entry is in one of [parts], is off until somebody switches it on.
bool _isOffByDefault(_Files files, List<String> parts, String feature) {
  for (final part in parts) {
    final text = files.read('$featureDomain/feature_manifest_$part.dart');
    final start = text.indexOf('feature: WorkspaceFeature.$feature,');
    if (start < 0) continue;
    final next = text.indexOf('feature: WorkspaceFeature.', start + 1);
    final entry = text.substring(start, next < 0 ? text.length : next);
    // a platform feature is off until it is chosen, whatever its default says
    return entry.contains('defaultOn: false') || entry.contains('FeatureTier.platform');
  }
  throw NewFeatureRefusal('$featureDomain: no manifest entry for $feature');
}

/// Refuses a migration outside the migrations folder, or one whose number is not the highest: the app's required schema
/// follows the last file.
void _checkMigration(_Files files, String path, int? number) {
  if (!RegExp('^$migrationsPath/' r'\d{4}_[a-z0-9_]+\.sql$').hasMatch(path) || number == null) {
    throw NewFeatureRefusal('--migration $path: expected $migrationsPath/NNNN_name.sql');
  }
  for (final f in Directory('${files.root}/$migrationsPath').listSync().whereType<File>()) {
    final name = f.path.split('/').last;
    final other = int.tryParse(name.split('_').first);
    if (other != null && name != path.split('/').last && other >= number) {
      throw NewFeatureRefusal('--migration $path: $name has the same or a higher number');
    }
  }
}

/// The values of the enum [name] in [text], the source of [path].
List<String> _enumValues(String text, String name, String path) {
  final start = text.indexOf('enum $name {');
  if (start < 0) throw NewFeatureRefusal('$path: no enum $name');
  final body = text.substring(start, text.indexOf('}', start));
  return [for (final m in RegExp(r'^  (\w+)[,;]', multiLine: true).allMatches(body)) m[1]!];
}

/// Appends [key] to the feature enum. Each value keeps a line of its own, which the tools that read this list rely on.
String _addEnumValue(String text, String key, String path) {
  final start = text.indexOf('enum WorkspaceFeature {');
  final last = RegExp(r'\n  \w+;\n').firstMatch(text.substring(start));
  if (last == null) throw NewFeatureRefusal('$path: the feature enum has no last value to follow');
  final end = start + last.end - ';\n'.length;
  return '${text.substring(0, end)},\n  $key${text.substring(end)}';
}

/// The manifest entry, under its description as the comment that says what the switch does.
String _manifestEntry(FeatureRequest request) {
  // A platform feature is off until somebody asks for it whatever its default says, so one that is on is a core one.
  final lines = [
    ..._wrapped('${request.description}${request.defaultOn ? '' : ' Asked for.'}'),
    '  ${request.reference}: FeatureManifestEntry(',
    '    feature: ${request.reference},',
    '    surface: FeatureSurface.${request.surface},',
    '    tier: FeatureTier.${request.defaultOn ? 'core' : 'platform'},',
    if (request.parent case final parent?) '    requires: WorkspaceFeature.$parent,',
    if (!request.defaultOn) '    defaultOn: false,',
    if (request.migrationNumber case final number?) '    since: $number,',
    '  ),',
  ];
  return lines.join('\n');
}

/// [text] as comment lines of at most 120 columns.
List<String> _wrapped(String text) {
  final lines = <String>[];
  var line = '  //';
  for (final word in text.split(RegExp(r'\s+'))) {
    if (line.length + 1 + word.length > 120) {
      lines.add(line);
      line = '  //';
    }
    line = '$line $word';
  }
  return lines..add(line);
}

/// Adds the feature to its level, whose set is written over several lines or, for a single feature, on one.
String _addToLevel(String text, FeatureRequest request, String path) {
  final level = request.level.split('/').last;
  final open = RegExp("SetupLevel\\(\\s*'$level',\\s*features: \\{").firstMatch(text);
  if (open == null) throw NewFeatureRefusal('$path: no level $level');
  final head = text.substring(0, open.end);
  final rest = text.substring(open.end);
  final (closing, added) = rest.startsWith('\n')
      ? ('\n    },', '\n      ${request.reference},')
      : ('}', ', ${request.reference}');
  final at = rest.indexOf(closing);
  if (at < 0) throw NewFeatureRefusal('$path: the level $level has no closing "${closing.trim()}"');
  return '$head${rest.substring(0, at)}$added${rest.substring(at)}';
}

/// Raises the number of default-off features the features screen test subtracts.
String _countOneMore(String text, FeatureRequest request, String path) {
  final count = RegExp(r'    expect\(onCount, featureManifest\.length - (\d+)\);').firstMatch(text);
  if (count == null) throw NewFeatureRefusal('$path: no count of the features that are off by default');
  return text.replaceRange(
    count.start,
    count.end,
    '    // ${request.key}: asked for.\n'
    '    expect(onCount, featureManifest.length - ${int.parse(count[1]!) + 1});',
  );
}

/// Adds the feature to the golden of the features each country offers. A new feature is offered in every country: one a
/// single country's law asks for is narrowed by hand in the manifest, and its golden rewritten then.
String _availabilityRow(String text, String key, String path) {
  final header = RegExp(r'^feature \| availableIn \| (.+)\n').firstMatch(text);
  if (header == null) throw NewFeatureRefusal('$path: no header naming the countries');
  final countries = header[1]!.split(' ').map((_) => 'y').join(' ');
  return '${text.trimRight()}\n$key | everywhere | $countries${text.endsWith('\n') ? '\n' : ''}';
}

/// Makes the app require schema [number], which is the last migration once the command's file is in place.
String _raiseSchema(String text, int number, String path) {
  final constant = RegExp(r'const int requiredSchemaVersion = \d+;');
  if (!constant.hasMatch(text)) throw NewFeatureRefusal('$path: no requiredSchemaVersion');
  return text.replaceFirst(constant, 'const int requiredSchemaVersion = $number;');
}

/// The ARB fragment of [locale]. Only the English one, the template, describes its keys to a translator.
String _fragment(FeatureRequest request, String locale) {
  final title = '${request.arbKey}Title';
  final description = '${request.arbKey}Desc';
  final described = locale == featureLocales.first;
  return '${const JsonEncoder.withIndent('  ').convert({
    '@@locale': locale,
    title: request.name,
    if (described) '@$title': {'description': 'the name of the feature switch ${request.key}'},
    description: request.description,
    if (described) '@$description': {'description': 'what the feature switch ${request.key} does, on the features page'},
  })}\n';
}

/// [text] with [added] put before the first [closing] after the [anchors], each looked for after the one before it.
String _insert(String text, List<String> anchors, String closing, String added, String path) {
  var at = 0;
  for (final anchor in anchors) {
    final found = text.indexOf(anchor, at);
    if (found < 0) throw NewFeatureRefusal('$path: the anchor "$anchor" is not there');
    at = found + anchor.length;
  }
  final end = text.indexOf(closing, at);
  if (end < 0) throw NewFeatureRefusal('$path: no closing "${closing.trim()}" after "${anchors.last}"');
  return '${text.substring(0, end)}$added${text.substring(end)}';
}

/// The repository's files as the plan changes them, in memory.
class _Files {
  _Files(this.root);

  final String root;
  final Map<String, String> changed = {};

  bool exists(String path) => File('$root/$path').existsSync();

  /// The text of [path], with the plan's own changes; a file that is not there is refused by name.
  String read(String path) {
    if (changed[path] case final text?) return text;
    if (!exists(path)) throw NewFeatureRefusal('$path: missing');
    return File('$root/$path').readAsStringSync();
  }

  /// Replaces the text of [path] by what [change] makes of it.
  void edit(String path, String Function(String text, String path) change) => changed[path] = change(read(path), path);

  /// Adds a new file.
  void add(String path, String text) => changed[path] = text;

  /// Refuses a change that would take a lib/ file over its length budget: the lint would refuse it afterwards, and which
  /// file to shorten or which other part to take is not the command's decision.
  void checkRoom() {
    final held = Budgets.load('$root/docs/design/CODE_HEALTH_BASELINE.json').maps['fileLength'] ?? const {};
    for (final e in changed.entries) {
      if (!e.key.startsWith('lib/') || !e.key.endsWith('.dart')) continue;
      final limit = held[e.key] ?? defaultFileLength;
      final lines = const LineSplitter().convert(e.value).length;
      if (lines > limit) {
        throw NewFeatureRefusal('${e.key}: $lines lines with the feature, $limit allowed; make room or name another part');
      }
    }
  }
}
