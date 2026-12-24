// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3828 -- the first download of the web app holds English only. The other languages are deferred libraries, reached through
// the loading part that tool/build_l10n.dart writes into the generated file. That holds only while nothing else imports a
// language, and while nothing writes over that part: an l10n.yaml makes flutter build, test, run and pub get do so.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/build_l10n.dart';
import 'lint_sources.dart';

final _language = RegExp(r"^\s*(?:import|export)\s+'[^']*app_localizations_(\w+)\.dart'([^;]*);", multiLine: true);

/// What the generator writes, as far as the tool looks at it.
const _generated = '''
import 'app_localizations_de.dart';
import 'app_localizations_en.dart';

  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
  ];

  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

AppLocalizations lookupAppLocalizations(Locale locale) {
  return AppLocalizationsEn();
}
''';

void main() {
  test('there is no l10n.yaml: its options stand in tool/build_l10n.dart', () {
    expect(File('l10n.yaml').existsSync(), isFalse,
        reason: 'with an l10n.yaml the Flutter tools write over the loading part in every build');
  });

  test('the generated file fetches every language but English', () {
    final source = File(generatedFile).readAsStringSync();
    final imports = {for (final m in _language.allMatches(source)) m.group(1)!: m.group(2)!.trim()};
    expect(imports.keys, containsAll(['de', 'en', 'es', 'fr', 'it']));
    for (final MapEntry(key: language, value: how) in imports.entries) {
      expect(how, language == languageInTheProgram ? '' : 'deferred as in_$language', reason: language);
    }
    expect(source, contains('Future<AppLocalizations> loadAppLocalizations(Locale locale)'),
        reason: 'run dart run tool/build_l10n.dart, not flutter gen-l10n');
  });

  test('nothing else brings a language into the first download', () {
    final offenders = [
      for (final f in filesWithExtension('lib', '.dart', recursive: true))
        if (f.path != generatedFile)
          for (final m in _language.allMatches(f.readAsStringSync()))
            if (m.group(1) != languageInTheProgram) '${f.path}: ${m.group(0)!.trim()}',
    ];
    expect(offenders, isEmpty, reason: 'wait for the language with loadAppLocalizations');
  });

  test('the tool puts English first and defers the others', () {
    final written = withLoadingPart(_generated);
    expect(written, contains("import 'app_localizations_de.dart' deferred as in_de;\nimport 'app_localizations_en.dart';"));
    expect(written, contains("<Locale>[\n    Locale('en'),\n    Locale('de'),\n  ]"));
    expect(written, contains('await in_de.loadLibrary();\n      fetched = in_de.AppLocalizationsDe();'));
    expect(written, isNot(contains('return AppLocalizationsEn();')));
  });

  test('a second run of the tool changes nothing, and a generator that fails leaves the file alone', () async {
    final folder = Directory.systemTemp.createTempSync('build_l10n');
    addTearDown(() => folder.deleteSync(recursive: true));
    final file = File('${folder.path}/app_localizations.dart');
    Future<int> generate() async {
      file.writeAsStringSync(_generated);
      return 0;
    }

    expect(await buildL10n(file, generate: generate), 0);
    final first = file.readAsStringSync();
    expect(first, contains('loadAppLocalizations'));
    expect(await buildL10n(file, generate: generate), 0);
    expect(file.readAsStringSync(), first);

    expect(await buildL10n(file, generate: () async => 1), 1);
    expect(file.readAsStringSync(), first);
  });

  test('the tool stops when the generator writes something else', () {
    expect(() => withLoadingPart(_generated.replaceFirst('SynchronousFuture', 'Future.value')), throwsStateError);
    expect(() => withLoadingPart(withLoadingPart(_generated)), throwsStateError, reason: 'written twice');
  });

  test('F-Droid may call the generator: what it writes there goes to a folder nobody reads', () {
    final swap = File('tool/fdroid_foss_swap.sh').readAsStringSync();
    expect(swap, contains('output-dir: build/l10n_not_used'));
  });
}
