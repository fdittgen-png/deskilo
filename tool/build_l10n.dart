// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Writes lib/l10n/app_localizations*.dart: `flutter gen-l10n`, then the loading part of app_localizations.dart (#3828).
//
// English is part of the program. The other languages are deferred libraries, which the web app fetches when a person or a
// document needs them; on a device they are simply there. What the generator writes itself has every language in the first
// download, or (use-deferred-loading) answers every look-up late, English too. So this tool replaces four places of its
// output: the imports of the languages, the order of the supported ones, the delegate's load, and the look-up at the end of
// the file.
//
// There is no l10n.yaml on purpose. While one stands in the project, flutter build, test, run and pub get call the generator
// themselves and would write over the loading part. The generator's options stand here instead.
//
// Usage:
//   dart run tool/build_arb.dart && dart run tool/build_l10n.dart
import 'dart:io';

/// What `flutter gen-l10n` is called with. It takes `--preferred-supported-locales` and drops it (Flutter 3.47), so
/// [withLoadingPart] puts English first.
const generatorArguments = [
  'gen-l10n',
  '--arb-dir=lib/l10n',
  '--template-arb-file=app_en.arb',
  '--output-localization-file=app_localizations.dart',
  '--output-class=AppLocalizations',
  '--output-dir=lib/l10n',
  '--nullable-getter',
  '--format',
];

const generatedFile = 'lib/l10n/app_localizations.dart';

/// The language that is always in the program, and the first of the supported ones: what a device in a language the app does
/// not ship falls back to.
const languageInTheProgram = 'en';

Future<void> main() async {
  if (File('l10n.yaml').existsSync()) {
    stderr.writeln('l10n.yaml is back: the Flutter tools then write over the loading part. '
        'Its options stand in tool/build_l10n.dart.');
    exitCode = 1;
    return;
  }
  exitCode = await buildL10n(File(generatedFile), generate: () async {
    final generator = await Process.start(_flutter(), generatorArguments, mode: ProcessStartMode.inheritStdio);
    return generator.exitCode;
  });
}

/// Lets [generate] write [file] and puts the loading part into it; answers the generator's exit code, and leaves the file as
/// it is when that is not 0.
Future<int> buildL10n(File file, {required Future<int> Function() generate}) async {
  final code = await generate();
  // on Windows the generator ends its lines as Windows does
  if (code == 0) file.writeAsStringSync(withLoadingPart(file.readAsStringSync().replaceAll('\r\n', '\n')));
  return code;
}

/// The flutter command this dart belongs to (`<flutter>/bin/cache/dart-sdk/bin/dart`): F-Droid's build has it on no path.
/// Any other dart takes the one on the path.
String _flutter() {
  final name = Platform.isWindows ? 'flutter.bat' : 'flutter';
  final beside = File.fromUri(File(Platform.resolvedExecutable).uri.resolve('../../../$name'));
  return beside.existsSync() ? beside.path : name;
}

/// [generated], the generator's app_localizations.dart, with the loading part in it. Throws a [StateError] when a place it
/// replaces is not there exactly once: another version of the generator writes something else, and this tool follows it.
String withLoadingPart(String generated) {
  final languages = [
    for (final m in RegExp(r"^import 'app_localizations_(\w+)\.dart';$", multiLine: true).allMatches(generated)) m.group(1)!,
  ];
  if (!languages.remove(languageInTheProgram) || languages.isEmpty) {
    throw StateError('$generatedFile does not import its languages one by one');
  }
  var text = generated;
  for (final l in languages) {
    text = _once(text, "import 'app_localizations_$l.dart';", "import 'app_localizations_$l.dart' deferred as in_$l;");
  }
  const first = "    Locale('$languageInTheProgram'),\n";
  const list = 'static const List<Locale> supportedLocales = <Locale>[\n';
  text = _once(_once(text, first, ''), list, list + first);
  text = _once(text, 'return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));', _load);
  const lookup = 'AppLocalizations lookupAppLocalizations(Locale locale) {';
  _once(text, lookup, lookup);
  return text.substring(0, text.indexOf(lookup)) + _loadingPart(languages);
}

/// [text] with the one [what] in it replaced by [by].
String _once(String text, String what, String by) {
  final at = text.indexOf(what);
  if (at < 0 || text.indexOf(what, at + 1) >= 0) {
    throw StateError('$generatedFile does not hold this exactly once: $what');
  }
  return text.replaceRange(at, at + what.length, by);
}

const _load = '''
final inMemory = loadedAppLocalizations(locale);
    return inMemory != null
        ? SynchronousFuture<AppLocalizations>(inMemory)
        : loadAppLocalizations(locale);''';

String _fetchCase(String l) => '''
    case '$l':
      await in_$l.loadLibrary();
      fetched = in_$l.AppLocalizations${l[0].toUpperCase()}${l.substring(1)}();
''';

String _loadingPart(List<String> languages) => '''
/// The languages in memory (tool/build_l10n.dart). English is part of the
/// program, the others are entered when they are first asked for.
final Map<String, AppLocalizations> _inMemory = <String, AppLocalizations>{
  '$languageInTheProgram': AppLocalizationsEn(),
};

/// Runs before each fetch in a test; null in the app.
Future<void> Function(String languageCode)? _beforeFetch;

/// The strings in the language of [locale], fetched when they are not in memory
/// yet. Throws when they cannot be fetched; the next call then asks again.
Future<AppLocalizations> loadAppLocalizations(Locale locale) async {
  final language = locale.languageCode;
  final known = _inMemory[language];
  if (known != null) return known;
  if (!AppLocalizations.delegate.isSupported(locale)) throw _unsupported(locale);
  await _beforeFetch?.call(language);
  final AppLocalizations fetched;
  switch (language) {
${languages.map(_fetchCase).join()}    default:
      throw _unsupported(locale);
  }
  return _inMemory[language] = fetched;
}

/// The strings in the language of [locale] when they are in memory, else null:
/// for a place that cannot wait and has something to say without them.
AppLocalizations? loadedAppLocalizations(Locale locale) =>
    _inMemory[locale.languageCode];

/// The strings in the language of [locale], at once. For tests, which have
/// every language in memory before they begin; the app waits with
/// [loadAppLocalizations].
@visibleForTesting
AppLocalizations lookupAppLocalizations(Locale locale) {
  final known = _inMemory[locale.languageCode];
  if (known != null) return known;
  if (!AppLocalizations.delegate.isSupported(locale)) throw _unsupported(locale);
  throw StateError('"\$locale" is not in memory: loadAppLocalizations waits for it.');
}

/// Leaves English alone in memory, as when the web app starts. [beforeFetch]
/// then runs before each fetch: what it throws is a fetch that fails, what it
/// waits for is a slow one.
@visibleForTesting
void forgetFetchedLanguages({
  Future<void> Function(String languageCode)? beforeFetch,
}) {
  _inMemory.removeWhere((language, _) => language != '$languageInTheProgram');
  _beforeFetch = beforeFetch;
}

FlutterError _unsupported(Locale locale) =>
    FlutterError('The app has no strings in "\$locale".');
''';
