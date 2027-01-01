// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3651, #3743 -- a number in a sentence gets its plural: "1 days" reads wrong
// in every language. The lint reads every message of every one of the five
// languages as a tree and checks EACH number placeholder of it:
//   * a count is inside a plural of its own, in every language (one pluralised
//     and one bare count in the same message is refused; a translation that
//     lost its plural is refused);
//   * a number that is not a count says so in the English description as
//     `[not a count: name, name]`, naming the placeholders and keeping its
//     reason as prose; an exemption that names no placeholder, or one that
//     does not exist, or one a language pluralises, is refused;
//   * a plural uses the language's own categories (`one`, `other`; `=0` only
//     for a sentence that differs for none), never `=1`; French `one` also
//     covers 0, so its form carries the number (or the same number as text,
//     already formatted: "{quantity} pièce") or an `=0` of its own;
//   * a number that arrives as text is a count too: before a word that is
//     counted ("{left} days left", "{quantity} pieces") the text stands in the
//     form of a plural, chosen by the number, in every language;
//   * no `(s)` in any language, and no English-only plural logic in code
//     (`count == 1 ? l10n.a : l10n.b`).
// What cannot be fixed yet is the baseline in docs/design/PLURAL_BASELINE.txt
// (`key placeholder language`), which only shrinks.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'icu_message.dart';
import 'lint_sources.dart';

const _languages = ['en', 'de', 'fr', 'es', 'it'];

final _marker = RegExp(r'\[not a count: ([^\]]*)\]', caseSensitive: false);

/// Code that picks between two messages on a number that is not a count of
/// things, with the reason it stays. The list only shrinks.
const _codeChoices = <String, String>{
  'lib/features/workspace/presentation/widgets/bi_export_sheet.dart':
      'a refresh happened or not (reads > 1), not a count of things',
  'lib/features/money/presentation/invoice_reminder_letter.dart':
      'reminder level 1 is the friendly letter: a position, not a count',
  'lib/features/money/presentation/report_defaults_reminder.dart':
      'reminder level 1 is the friendly letter: a position, not a count',
  'lib/features/money/presentation/widgets/expense_schedule_texts.dart':
      'every 1 is the word daily / weekly / monthly / yearly; the plural of '
      'the others lives in the scheduleEvery… messages',
  'lib/features/money/presentation/widgets/setup_reminders_step.dart':
      'reminder level 1 has its own sentence: a position, not a count',
  'lib/features/events/presentation/widgets/event_feed_tile.dart':
      'a collapsed row shows the times mark from 2 on: a multiplier, no noun',
};

typedef Arbs = Map<String, Map<String, dynamic>>;

Set<String> _numberPlaceholders(Map<dynamic, dynamic> meta) => {
  for (final MapEntry(:key, :value)
      in ((meta['placeholders'] as Map<dynamic, dynamic>?) ?? {}).entries)
    if (value is Map && (value['type'] == 'int' || value['type'] == 'num'))
      '$key',
};

/// The text placeholders that hold a number the page has already written, as
/// arb_formatted_placeholder_test.dart knows them: they carry the number too.
Set<String> _formattedNumbers(Map<dynamic, dynamic> meta) => {
  if ('${meta['description']}'.contains('formatted'))
    for (final MapEntry(:key, :value)
        in ((meta['placeholders'] as Map<dynamic, dynamic>?) ?? {}).entries)
      if (value is Map &&
          value['type'] == 'String' &&
          const {'quantity', 'amount', 'number'}.contains(key))
        '$key',
};

/// The words of each language a number is said with: times, quantities, and the
/// things the app counts. A language leaves out a word that also means something
/// else after an amount (French "reçus" is "received", Spanish "pedidos" too).
final _counted = <String, RegExp>{
  'en': _after(
    'hours|days|nights|weeks|months|years|minutes|pieces?|units|rows|lines|'
    'records|files|bills|invoices|documents|receipts|orders|bookings|'
    'reminders|items|places|people|customers|suppliers|members|settings|'
    'templates|payouts|digits|characters|levels|combinations|debtors',
    // "{n} received orders" and "{n} seat-hours", never "{amount} to invoices"
    between: '(?:(?!(?:to|on|in|of|as|at|by|for|from|per|and|or) )[a-z]+[ -])?',
  ),
  'de': _after(
    '(?:[A-Z][a-zäöü]*)?[Ss]tunden|Tagen?|Nächten?|Wochen|Monaten?|Jahren?|Minuten|Stück|'
    'Einheiten|Zeilen|Positionen|Datensätzen?|Dateien|Rechnungen|Belegen?|'
    'Bestellungen|Buchungen|Mahnungen|Erinnerungen|Artikeln?|Plätzen?|'
    'Personen|Kunden|Lieferanten|Mitgliedern?|Einstellungen|Vorlagen|'
    'Auszahlungen|Stellen|Zeichen|Ebenen|Kombinationen|Schuldnern?',
  ),
  'fr': _after(
    'heures|jours|nuits|semaines|mois|ans|minutes|pièces?|unités|lignes|'
    'enregistrements|fichiers|factures|documents|commandes|réservations|'
    'relances|rappels|articles|places|personnes|clients|fournisseurs|'
    'membres|réglages|modèles|versements|chiffres|caractères|niveaux|'
    'combinaisons|débiteurs',
  ),
  'es': _after(
    'horas|días|noches|semanas|meses|años|minutos|piezas?|unidades|filas|'
    'líneas|registros|archivos|facturas|documentos|recibos|reservas|'
    'recordatorios|artículos|plazas|personas|clientes|proveedores|miembros|'
    'ajustes|plantillas|pagos|dígitos|caracteres|niveles|combinaciones|'
    'deudores',
  ),
  'it': _after(
    'ore|giorni|notti|settimane|mesi|anni|minuti|pezz[io]|unità|righe|'
    'registrazioni|file|fatture|documenti|ricevute|ordini|prenotazioni|'
    'solleciti|promemoria|articoli|posti|persone|clienti|fornitori|membri|'
    'impostazioni|modelli|pagamenti|cifre|caratteri|livelli|combinazioni|'
    'debitori',
  ),
};

/// A text that begins, after a space, with one of [words].
RegExp _after(String words, {String between = ''}) =>
    RegExp('^[ \u00a0\u202f]+$between(?:$words)(?!\\p{L})', unicode: true);

/// The arguments of [nodes] that stand before a counted word of [lang] outside
/// every plural, and so read "1 days" for one.
Iterable<String> _beforeCounted(List<IcuNode> nodes, String lang) sync* {
  for (final (i, node) in nodes.indexed) {
    switch (node) {
      case IcuChoice(kind: 'select', :final cases):
        for (final (_, body) in cases) {
          yield* _beforeCounted(body, lang);
        }
      case IcuArg(:final name) when i + 1 < nodes.length:
        if (nodes[i + 1] case IcuText(:final text)
            when _counted[lang]!.hasMatch(text)) {
          yield name;
        }
      case _:
    }
  }
}

/// Every finding, as `key placeholder language: what`.
List<String> plurals(Arbs arbs) {
  final en = arbs['en']!;
  final out = <String>[];
  for (final MapEntry(:key, :value) in en.entries) {
    if (key.startsWith('@') || value is! String) continue;
    final meta = (en['@$key'] as Map?) ?? const {};
    final description = '${meta['description']}';
    final numbers = _numberPlaceholders(meta);
    final formatted = _formattedNumbers(meta);
    final marker = _marker.firstMatch(description);
    final exempt = <String>{
      if (marker != null)
        for (final n in marker.group(1)!.split(','))
          if (n.trim().isNotEmpty) n.trim(),
    };
    if (marker != null && exempt.isEmpty) {
      out.add('$key -: the exemption names no placeholder');
    }
    final written = {
      for (final lang in _languages)
        if (arbs[lang]![key] case final String text)
          ..._beforeCounted(parseIcu(text), lang),
    };
    for (final n in exempt) {
      if (!numbers.contains(n) && !written.contains(n)) {
        out.add(
          '$key $n: exempted but not a number placeholder of the message',
        );
      }
    }
    for (final lang in _languages) {
      final text = arbs[lang]![key];
      if (text is! String) continue;
      final nodes = parseIcu(text);
      for (final n in _beforeCounted(nodes, lang).toSet()) {
        if (!numbers.contains(n) && !exempt.contains(n)) {
          out.add('$key $n $lang: a count that arrives as text (no plural)');
        }
      }
      final bare = bareArgs(nodes);
      final plural = pluralArgs(nodes);
      for (final n in numbers) {
        if (exempt.contains(n)) {
          if (plural.contains(n)) {
            out.add('$key $n $lang: exempted but it has a plural');
          }
          continue;
        }
        if (bare.contains(n)) {
          out.add('$key $n $lang: a bare count (outside a plural of its own)');
        } else if (!plural.contains(n) && allArgs(nodes).contains(n)) {
          out.add('$key $n $lang: no plural');
        } else if (!plural.contains(n)) {
          out.add('$key $n $lang: the placeholder is missing');
        }
      }
      for (final c in choicesOf(nodes).where((c) => c.kind == 'plural')) {
        final selectors = [for (final k in c.cases) k.$1];
        for (final s in selectors) {
          if (!allowedPluralSelectors.contains(s)) {
            out.add(
              '$key ${c.name} $lang: plural case "$s" (use one / other, =0)',
            );
          }
        }
        if (!selectors.contains('other') || !selectors.contains('one')) {
          out.add('$key ${c.name} $lang: a plural needs `one` and `other`');
        }
        if (oneCoversZero.contains(lang) && !selectors.contains('=0')) {
          final one = c.cases.where((k) => k.$1 == 'one');
          for (final k in one) {
            final reads =
                allArgs(k.$2).contains(c.name) ||
                formatted.any(allArgs(k.$2).contains) ||
                k.$2.any((n) => n is IcuText && n.text.contains('#'));
            if (!reads) {
              out.add(
                '$key ${c.name} $lang: `one` covers 0 here but its form does '
                'not carry the number',
              );
            }
          }
        }
      }
      if (text.contains('(s)')) {
        out.add('$key - $lang: "(s)" instead of a plural');
      }
    }
  }
  return out;
}

Arbs _read() => {
  for (final l in _languages)
    l: jsonDecode(
      File('lib/l10n/app_$l.arb').readAsStringSync(),
    ) as Map<String, dynamic>,
};

Set<String> _baseline() => {
  for (final l in File('docs/design/PLURAL_BASELINE.txt').readAsLinesSync())
    if (l.trim().isNotEmpty && !l.startsWith('#')) l.trim(),
};

/// `key placeholder language` of a finding, the baseline's line.
String _line(String finding) => finding.split(':').first.trim();

/// A one-message planted catalogue in each language.
Arbs _planted(
  String key,
  Map<String, String> texts, {
  String description = 'planted',
  List<String> numbers = const ['n'],
  String type = 'int',
}) => {
  for (final l in _languages)
    l: {
      key: texts[l] ?? texts['en']!,
      if (l == 'en')
        '@$key': {
          'description': description,
          'placeholders': {
            for (final n in numbers) n: {'type': type},
          },
        },
    },
};

void main() {
  test('every count of every language is in a plural of its own (#3743)', () {
    final fresh = {for (final f in plurals(_read())) f}
        .where((f) => !_baseline().contains(_line(f)));
    expect(
      fresh,
      isEmpty,
      reason:
          'A count in a sentence is an ICU plural in all five languages '
          '({n, plural, one{…} other{…}}). A number that is not a count is '
          "named in the message's description: [not a count: n].\n"
          '${fresh.join('\n')}',
    );
  });

  test('the baseline only shrinks: a fixed message leaves it', () {
    final found = plurals(_read()).map(_line).toSet();
    final stale = _baseline().difference(found);
    expect(
      stale,
      isEmpty,
      reason:
          'These are right now (or gone): delete their lines from '
          'docs/design/PLURAL_BASELINE.txt.\n${stale.join('\n')}',
    );
  });

  test('code does not choose between two messages on a count', () {
    final choice = RegExp(
      r'(?:==|!=|<=|>=|<|>)\s*[12]\s*\?\s*\(?\s*\w*(?:l10n|loc|words)\w*\.\w+',
    );
    final found = <String>[];
    final listed = <String>{};
    for (final f in appAndPackageFiles()) {
      final path = f.path.replaceAll(r'\', '/');
      final text = File(f.path).readAsStringSync();
      for (final m in choice.allMatches(text)) {
        if (_codeChoices.containsKey(path)) {
          listed.add(path);
          continue;
        }
        final line = text.substring(0, m.start).split('\n').length;
        found.add('$path:$line');
      }
    }
    expect(
      _codeChoices.keys.toSet().difference(listed),
      isEmpty,
      reason: 'these no longer choose on a number: drop them from _codeChoices',
    );
    expect(
      found,
      isEmpty,
      reason:
          'English-only plural logic: give the message a plural in the ARB '
          'files and pass the number (#3743).\n${found.join('\n')}',
    );
  });

  group('the lint bites (planted catalogues)', () {
    test('a clean message is silent', () {
      final clean = _planted('x', {
        'en': '{n, plural, one{{n} day} other{{n} days}}',
        'fr': '{n, plural, one{{n} jour} other{{n} jours}}',
      });
      expect(plurals(clean), isEmpty);
    });

    test('one pluralised and one bare count in the same message', () {
      final mixed = _planted(
        'x',
        {
          'en': '{n, plural, one{one booking} other{{n} bookings}} for {days} days',
        },
        numbers: ['n', 'days'],
      );
      expect(
        plurals(mixed).where((f) => f.startsWith('x days en')),
        isNotEmpty,
      );
    });

    test('a translation whose plural was dropped', () {
      final dropped = _planted('x', {
        'en': '{n, plural, one{{n} day} other{{n} days}}',
        'de': '{n} Tage',
      });
      expect(plurals(dropped), [
        'x n de: a bare count (outside a plural of its own)',
      ]);
    });

    test('an exemption that names no placeholder', () {
      final bare = _planted('x', {
        'en': 'Column {n}',
      }, description: 'a column number [not a count: ]');
      expect(plurals(bare), isNotEmpty);
      final legacy = _planted('x', {
        'en': 'Column {n}',
      }, description: 'The number is not a count: it is a column number.');
      expect(plurals(legacy), isNotEmpty);
      final named = _planted('x', {
        'en': 'Column {n}',
      }, description: 'a column number [not a count: n]');
      expect(plurals(named), isEmpty);
    });

    test('an exemption does not hide the other count of the message', () {
      final one = _planted(
        'x',
        {'en': 'Line {line}: {n} errors'},
        description: 'a line [not a count: line]',
        numbers: ['line', 'n'],
      );
      expect(plurals(one).where((f) => f.startsWith('x n ')), isNotEmpty);
    });

    test('the case set: =1 is refused; French one carries its number', () {
      final eq1 = _planted('x', {
        'en': '{n, plural, =1{one day} other{{n} days}}',
      });
      expect(plurals(eq1).where((f) => f.contains('"=1"')), isNotEmpty);
      final fr = _planted('x', {
        'en': '{n, plural, one{one day} other{{n} days}}',
        'fr': '{n, plural, one{un jour} other{{n} jours}}',
      });
      expect(
        plurals(fr)
            .where((f) => f.contains('x n fr') && f.contains('covers 0')),
        isNotEmpty,
      );
      final fr0 = _planted('x', {
        'en': '{n, plural, one{one day} other{{n} days}}',
        'fr': '{n, plural, =0{aucun jour} one{un jour} other{{n} jours}}',
      });
      expect(plurals(fr0).where((f) => f.contains('covers 0')), isEmpty);
    });

    test('French one carries its number as text only when that text is the number', () {
      Arbs line(String description) {
        final arbs = _planted('x', {
          'en': '{n, plural, one{{quantity} day} other{{quantity} days}}',
          'fr': '{n, plural, one{{quantity} jour} other{{quantity} jours}}',
        }, description: description);
        ((arbs['en']!['@x'] as Map)['placeholders'] as Map)['quantity'] = {'type': 'String'};
        return arbs;
      }

      expect(plurals(line('days, {quantity} is already formatted')).where((f) => f.contains('covers 0')), isEmpty);
      expect(plurals(line('days')).where((f) => f.contains('covers 0')), isNotEmpty);
    });

    test('a count that arrives as text, in one language or in all', () {
      Iterable<String> found(Map<String, String> texts, {String description = 'planted'}) =>
          plurals(_planted('x', texts, type: 'String', description: description)).map(_line);
      expect(found({
        'en': '{n} days left',
        'de': 'Noch {n} Tage',
        'fr': '{n} jours restants',
        'es': '{n} días restantes',
        'it': '{n} giorni rimasti',
      }), ['x n en', 'x n de', 'x n fr', 'x n es', 'x n it']);
      expect(found({'en': '{n} pieces in stock', 'de': 'Bestand: {n}', 'fr': 'Stock : {n}', 'es': 'Existencias: {n}', 'it': 'Giacenza: {n}'}), ['x n en']);
      // a unit that never changes: "36 piece"
      expect(found({
        'en': '{n} piece in stock',
        'de': '{n} Stück am Lager',
        'fr': '{n} pièce en stock',
        'es': '{n} pieza en existencias',
        'it': '{n} pezzo in giacenza',
      }), ['x n en', 'x n de', 'x n fr', 'x n es', 'x n it']);
      expect(found({'en': '{n} received orders'}), contains('x n en'));
      expect(found({'en': '{n} seat-hours'}), contains('x n en'));
      // a name, an amount or a word that only begins like a counted one
      for (final text in ['{n} to invoices', '{n} received', '{n} filesystem', '{n}: days']) {
        expect(found({'en': text}), isEmpty, reason: text);
      }
      expect(found({'en': '{n} characters'}, description: 'a limit [not a count: n]'), isEmpty);
      // the text in the form a number chose
      final chosen = _planted('x', {
        'en': '{days, plural, one{{n} day left} other{{n} days left}}',
        'fr': '{days, plural, =0{{n} jour restant} one{{n} jour restant} other{{n} jours restants}}',
      }, numbers: ['days']);
      expect(plurals(chosen), isEmpty);
    });

    test('"(s)" is refused', () {
      final s = _planted('x', {
        'en': '{n, plural, one{{n} file(s)} other{{n} file(s)}}',
      });
      expect(plurals(s).where((f) => f.contains('"(s)"')), isNotEmpty);
    });
  });
}
