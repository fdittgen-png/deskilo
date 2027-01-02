// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The languages DesKilo ships are one list: the ARB bundles, as
// `AppLocalizations.supportedLocales` reads them. Every other place that
// names them as a closed list — a Dart set, the ARB merge tool, a web page,
// an Edge function, the latest definition of a SQL function or a table's
// check — names exactly those languages. A sixth bundle therefore turns this
// test red at every place that still lists five, which is the checklist of
// `docs/guides/ADDING_A_LANGUAGE.md`.
//
// What counts as a closed list: a bracketed literal (`[...]`, `{...}`,
// `array[...]`, `in (...)`) of three or more quoted two-letter codes, every
// one of them a shipped language (so a list of country codes with `ch` or
// `gb` in it is not one), and a map of languages to their endonyms
// (`'en': 'English'`). Translated content keyed by language (demo seeds,
// template synonyms) is not a closed list: a language without an entry
// reads the English one.
//
// SQL: only the latest `create function` of a name counts, and for a table
// check the latest statement that writes `<column> in (...)` for that
// table; a migration that is already applied is never edited, a new one
// redefines. Lists inside `do` blocks patch a function's text and are
// superseded by the function's next full definition.
import 'dart:io';

import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/lib_roots.dart';
import 'lint_sources.dart';

/// The roots whose text files are read, with the extensions read in each.
final _textRoots = <(String, List<String>)>[
  ('lib', ['.dart']),
  for (final root in packageLibRoots()) (root, ['.dart']),
  ('tool', ['.dart', '.mjs', '.js']),
  ('web', ['.js', '.mjs', '.html']),
  ('supabase/functions', ['.ts']),
];

/// Lists that name the languages of something else than the app, by path,
/// with the reason. They follow their own source, not the bundles.
const _ownLists = <String, String>{
  // The board's screen speaks the languages compiled into its firmware
  // (firmware/till/main/strings.c); the app offers only those.
  'lib/core/devices/esp_rom/board_settings.dart': 'the board firmware',
};

const _code = r'''(?:'[a-z]{2}'|"[a-z]{2}")''';
const _item = r'''(?:'[a-z]{2}'|"[a-z]{2}"|''|"")''';

/// A bracketed literal of quoted codes. An opening parenthesis right after an
/// identifier is a call's argument list, not a list.
final _list = RegExp(
  '(?:(?<![\\w])\\(|\\[|\\{)\\s*((?:$_item\\s*,\\s*){2,}$_item)\\s*,?\\s*[\\]})]',
);

/// The first entry of a map of languages to their endonyms.
final _endonymMap = RegExp(r'''['"]en['"]\s*:\s*['"]English['"]''');

Set<String> _codes(String literal) => {
  for (final m in RegExp(_code).allMatches(literal))
    m.group(0)!.substring(1, 3),
};

int _codeCount(String literal) => RegExp(_code).allMatches(literal).length;

/// The closed lists of [shipped] found in [text]: their offsets and codes.
List<(int, Set<String>)> closedLists(String text, Set<String> shipped) => [
  for (final m in _list.allMatches(text))
    if (_codeCount(m.group(1)!) >= 3 &&
        shipped.containsAll(_codes(m.group(1)!)))
      (m.start, _codes(m.group(1)!)),
  for (final m in _endonymMap.allMatches(text))
    (m.start, _mapKeys(text, m.start)),
];

Set<String> _mapKeys(String text, int at) {
  final open = text.lastIndexOf('{', at);
  final close = text.indexOf('}', at);
  return {
    for (final k in RegExp(
      r'''['"]([a-z]{2})['"]\s*:''',
    ).allMatches(text.substring(open, close)))
      k.group(1)!,
  };
}

int _line(String text, int offset) =>
    '\n'.allMatches(text.substring(0, offset)).length + 1;

/// Every closed list in the app, tool, web and Edge sources that does not
/// name exactly [shipped], as `path:line {codes}`.
List<String> textListsOff(Set<String> shipped) => [
  for (final (root, extensions) in _textRoots)
    for (final extension in extensions)
      for (final file in filesWithExtension(root, extension, recursive: true))
        if (!file.path.contains('/node_modules/') &&
            !_ownLists.containsKey(file.path))
          for (final (offset, codes) in closedLists(
            file.readAsStringSync(),
            shipped,
          ))
            if (!_same(codes, shipped))
              '${file.path}:${_line(file.readAsStringSync(), offset)} '
                  '${codes.toList()..sort()}',
];

bool _same(Set<String> a, Set<String> b) =>
    a.length == b.length && a.containsAll(b);

final _function = RegExp(
  r'create\s+(?:or\s+replace\s+)?function\s+([\w."]+)\s*\(',
  caseSensitive: false,
);
final _drop = RegExp(
  r'drop\s+function\s+(?:if\s+exists\s+)?([\w."]+)',
  caseSensitive: false,
);
final _doBlock = RegExp(r'\bdo\s+(\$\w*\$)', caseSensitive: false);
final _bodyStart = RegExp(r'\bas\s+(\$\w*\$)', caseSensitive: false);
final _table = RegExp(
  r'(?:create|alter)\s+table\s+(?:if\s+(?:not\s+)?exists\s+)?(?:only\s+)?([\w."]+)',
  caseSensitive: false,
);
final _checkedColumn = RegExp(
  r'(\w+)\s+(?:not\s+)?in\s*$',
  caseSensitive: false,
);

String _withoutComments(String sql) => sql
    .replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '')
    .replaceAll(RegExp(r'--[^\n]*'), '');

String _name(String raw) =>
    raw.toLowerCase().replaceAll('"', '').replaceFirst('public.', '');

/// The SQL units that hold a closed list after every migration of [files]
/// ran, in order: `function <name>` or `check <table>.<column>`, mapped to
/// the list each one holds now and where it was last written.
Map<String, (Set<String>, String)> sqlLists(
  List<File> files,
  Set<String> shipped,
) {
  final units = <String, (Set<String>, String)?>{};
  for (final file in files) {
    final sql = _withoutComments(file.readAsStringSync());
    final bodies = <(int, int)>[];
    for (final drop in _drop.allMatches(sql)) {
      units['function ${_name(drop.group(1)!)}'] = null;
    }
    final defs = _function.allMatches(sql).toList();
    for (final (i, def) in defs.indexed) {
      final next = i + 1 < defs.length ? defs[i + 1].start : sql.length;
      final start = _bodyStart.firstMatch(sql.substring(def.end, next));
      if (start == null) continue;
      final from = def.end + start.end;
      final to = sql.indexOf(start.group(1)!, from);
      if (to < 0) continue;
      bodies.add((def.start, to));
      final lists = closedLists(sql.substring(from, to), shipped);
      units['function ${_name(def.group(1)!)}'] = lists.isEmpty
          ? null
          : (
              lists.first.$2,
              '${file.path}:${_line(sql, from + lists.first.$1)}',
            );
    }
    for (final block in _doBlock.allMatches(sql)) {
      final to = sql.indexOf(block.group(1)!, block.end);
      if (to > 0) bodies.add((block.start, to));
    }
    for (final (offset, codes) in closedLists(sql, shipped)) {
      if (bodies.any((b) => offset > b.$1 && offset < b.$2)) continue;
      final before = sql.substring(0, offset);
      final table = _table.allMatches(before).lastOrNull;
      final column = _checkedColumn.firstMatch(before);
      if (table == null || column == null) continue;
      units['check ${_name(table.group(1)!)}.${column.group(1)!.toLowerCase()}'] =
          (codes, '${file.path}:${_line(sql, offset)}');
    }
  }
  return {
    for (final MapEntry(:key, :value) in units.entries) key: ?value,
  };
}

void main() {
  final shipped = {
    for (final l in AppLocalizations.supportedLocales) l.languageCode,
  };
  final migrations = sqlFiles('supabase/migrations');

  test('the ARB bundles are the shipped languages', () {
    final bundles = {
      for (final f in filesWithExtension('lib/l10n', '.arb'))
        RegExp(r'app_([a-z]{2})\.arb$').firstMatch(f.path)?.group(1),
    }..remove(null);
    expect(bundles, shipped);
  });

  test('every shipped language has its help guide and anchors', () {
    for (final language in shipped) {
      expect(
        File('assets/help/$language.md').existsSync(),
        isTrue,
        reason: 'assets/help/$language.md',
      );
      expect(
        File('assets/help/$language.anchors.json').existsSync(),
        isTrue,
        reason: 'assets/help/$language.anchors.json',
      );
    }
  });

  test('every closed list in the app, tools, web and Edge names them', () {
    expect(
      textListsOff(shipped),
      isEmpty,
      reason:
          'each list names exactly $shipped; see '
          'docs/guides/ADDING_A_LANGUAGE.md',
    );
  });

  test('every SQL function and check that lists languages names them', () {
    final units = sqlLists(migrations, shipped);
    expect(units, isNotEmpty);
    expect(
      [
        for (final MapEntry(:key, value: (codes, where)) in units.entries)
          if (!_same(codes, shipped))
            '$key at $where ${codes.toList()..sort()}',
      ],
      isEmpty,
      reason: 'a new migration redefines each of them with $shipped',
    );
  });

  // The procedure's promise: adding a bundle is enough to be told every
  // place that still lists the old languages. With a sixth language this
  // scan must name the sites a maintainer edits, in each kind of source.
  test('a sixth language is reported at every closed list', () {
    final six = {...shipped, 'nl'};
    final text = textListsOff(six).join('\n');
    for (final site in [
      'tool/build_arb.dart',
      'lib/core/locale/report_language.dart',
      'lib/features/help/presentation/help_assets.dart',
      'web/boot_status.js',
      'supabase/functions/send-push/index.ts',
      'lib/features/workspace/presentation/widgets/invitation_text.dart',
    ]) {
      expect(text, contains(site), reason: site);
    }
    for (final own in _ownLists.keys) {
      expect(text, isNot(contains(own)), reason: _ownLists[own]);
    }
    final sql = sqlLists(migrations, six).keys;
    expect(sql, contains('function document_language_supported'));
    expect(sql, contains('function set_personal_preferences'));
  });

  test('the scan tells a list from a call and from country codes', () {
    const languages = {'en', 'fr', 'de', 'es', 'it'};
    expect(closedLists("f('it', 'fr', 'de')", languages), isEmpty);
    expect(closedLists("const c = {'de', 'fr', 'ch'};", languages), isEmpty);
    expect(
      closedLists("x not in ('', 'en', 'fr', 'de')", languages),
      hasLength(1),
    );
    expect(closedLists("array['de', 'en', 'es']", languages), hasLength(1));
    expect(
      closedLists(
        'const m = {"en": "English", "fr": "Français"};',
        languages,
      ).single.$2,
      {'en', 'fr'},
    );
  });
}
