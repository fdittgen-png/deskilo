// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3488 -- names sort by their folded form, then by the raw strings.
import 'dart:io';

import 'package:deskilo/core/text/collation.dart';
import 'package:flutter_test/flutter_test.dart';

/// The words the app and the server fold, each with its fold, as the test of the server holds them.
List<(String, String)> _sharedWords() {
  final text = File('supabase/tests/database/search_without_accents.sql').readAsStringSync();
  final block = text.split('-- BEGIN FOLDED WORDS')[1].split('-- END FOLDED WORDS').first;
  // U&'e\0301' names a character by its number, as SQL writes it
  String said(RegExpMatch m, int at) {
    final word = m[at + 1]!.replaceAll("''", "'");
    if (m[at] == null) return word;
    return word.replaceAllMapped(RegExp(r'\\([0-9A-F]{4})'), (c) => String.fromCharCode(int.parse(c[1]!, radix: 16)));
  }

  final pair = RegExp(r"\((U&)?'((?:[^']|'')*)', (U&)?'((?:[^']|'')*)'\)");
  return [for (final m in pair.allMatches(block)) (said(m, 1), said(m, 3))];
}

void main() {
  test('names are ordered as a person counts, whatever their case and accents', () {
    final names = ['Desk 10', 'desk 2', 'Écran 1', 'Desk 1', 'Desk', 'Salle'];
    expect(names..sort(compareNatural), ['Desk', 'Desk 1', 'desk 2', 'Desk 10', 'Écran 1', 'Salle']);
  });

  test('each shared word folds in the app as it does on the server', () {
    final words = _sharedWords();
    expect(words.length, greaterThan(25), reason: 'the block of words is not read');
    for (final (word, folded) in words) {
      expect(foldForSearch(word), folded, reason: word);
      expect(foldForSearch(folded), folded, reason: '$word, folded again');
    }
  });

  test('the shared words hold every letter that folds, large and small', () {
    final held = _sharedWords().map((w) => w.$1).join();
    for (var code = 0x80; code < 0x250; code++) {
      final letter = String.fromCharCode(code);
      if (foldForSearch(letter) == letter.toLowerCase()) continue;
      expect(held.contains(letter), isTrue, reason: '$letter is folded by the app and no shared word holds it');
    }
  });

  test('a letter with a separate accent mark folds as the one letter does', () {
    expect(foldForSearch('Pe\u{301}zenas'), 'pezenas');
    expect(foldForSearch('\u{130}zmir'), 'izmir');
    expect(foldForSearch('\u{301}'), '\u{301}', reason: 'a mark alone is not an empty search, which finds everything');
  });

  test('accented initials sit beside their plain letter, case ignored', () {
    final names = ['Zoé', 'Émile', 'emil', 'Über', 'Uber', 'Ñandú', 'Nadal']
      ..sort(compareNames);
    // `emil` folds before `emile`; `Uber`/`Über` fold equal and fall back to
    // the raw strings, so the order is total.
    expect(names, ['emil', 'Émile', 'Nadal', 'Ñandú', 'Uber', 'Über', 'Zoé']);
  });

  test('the code-point order this replaces put accents after Z', () {
    expect('Émile'.compareTo('Zoé'), greaterThan(0));
    expect(compareNames('Émile', 'Zoé'), lessThan(0));
    expect('Über'.compareTo('Zimmer'), greaterThan(0));
    expect(compareNames('Über', 'Zimmer'), lessThan(0));
    expect('Ñandú'.compareTo('Zapata'), greaterThan(0));
    expect(compareNames('Ñandú', 'Zapata'), lessThan(0));
  });

  test('ß, œ and æ fold to their letter pairs; equal names compare equal', () {
    expect(compareNames('Straße', 'Strasse'), isNonZero);
    expect(compareNames('Strasse', 'Straße'), -compareNames('Straße', 'Strasse'));
    expect(compareNames('Œuvre', 'Oeuvre'), isNonZero);
    expect(compareNames('Œuvre', 'Oez'), lessThan(0));
    expect(compareNames('Anna', 'Anna'), 0);
    expect(compareNames('anna', 'Anna'), isNonZero);
  });
}
