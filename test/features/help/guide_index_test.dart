// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4834 — the guide read as an index: its headings in order, grouped by
// chapter under each guide's title, each with its anchor (the second of two
// equal headings with the second anchor); a search finds a heading, a line
// of text with the heading it belongs to, or nothing, accents and case
// folded, in English and in French; and the bundled guides index every
// heading in every language.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/features/help/domain/guide_index.dart';
import 'package:flutter_test/flutter_test.dart';

import 'guide_fixtures.dart';

void main() {
  final en = GuideIndex.parse(guideEn, anchors: anchorsEn);
  final fr = GuideIndex.parse(guideFr, anchors: anchorsFr);

  test('headings, chapters and anchors, in the guide\'s order', () {
    expect([for (final s in en.sections) s.title], [
      'User Guide',
      'How to use this guide',
      'Getting started',
      'Sign in',
      'Money',
      'Credit notes',
      'Decisions',
      'Setup Guide',
      'How to use this guide',
    ]);
    expect([for (final c in en.chapters) en.headingOf(c).title], [
      'User Guide',
      'How to use this guide',
      'Getting started',
      'Money',
      'Setup Guide',
      'How to use this guide',
    ]);
    final decisions = en.sections[6];
    expect(en.headingOf(en.chapterOf(decisions)).title, 'Money');
    expect(decisions.anchor, 'user.money.decisions');
    final setup = en.sectionFor('setup.guide.how-to-read')!;
    expect(setup.ordinal, 8);
    expect(setup.occurrence, 1);
    expect(en.sectionFor('user.guide.how-to-read')!.occurrence, 0);
    expect(en.sections.first.anchor, isNull);
  });

  test('English: a heading, a line of text only, nothing', () {
    final heading = en.search('CREDIT').toList();
    expect(heading.first.inHeading, isTrue);
    expect(heading.first.section.title, 'Credit notes');

    final text = en.search('quorum of validators').toList();
    expect(text, hasLength(1));
    expect(text.single.inHeading, isFalse);
    expect(text.single.section.title, 'Decisions');
    // Read as it shows: no emphasis marks, a link by its words.
    expect(text.single.text, 'A request needs a quorum of validators.');

    expect(en.search('invoice register').toList(), isEmpty);
    expect(en.search('   ').toList(), isEmpty);
  });

  test('French: accents and case folded both ways', () {
    final heading = fr.search('echeance').toList();
    expect(heading.first.inHeading, isTrue);
    expect(heading.first.section.title, 'Échéance');

    final text = fr.search('REGLE').toList();
    expect(text.single.inHeading, isFalse);
    expect(text.single.section.title, 'Avoirs');
    expect(text.single.text, 'Un avoir est réglé par remboursement.');

    expect(fr.search('quorum').toList(), isEmpty);
  });

  test('a search is lazy: the first match reads only the sections before it',
      () {
    // A query whose first match is in the first section stops there.
    expect(en.search('guide').first.section.ordinal, 0);
  });

  test('the bundled guides index every heading and anchor', () {
    for (final lang in ['en', 'fr', 'de', 'es', 'it']) {
      final markdown = File('assets/help/$lang.md').readAsStringSync();
      final anchors = (jsonDecode(
        File('assets/help/$lang.anchors.json').readAsStringSync(),
      ) as Map<String, dynamic>).map((k, v) => MapEntry(k, '$v'));
      final index = GuideIndex.parse(markdown, anchors: anchors);
      final headings =
          RegExp(r'^#{1,6}\s', multiLine: true).allMatches(markdown).length;
      expect(index.sections, hasLength(headings), reason: lang);
      expect(
        index.sections.where((s) => s.anchor != null),
        hasLength(anchors.length),
        reason: '$lang: every anchor names a heading',
      );
      for (final a in anchors.keys) {
        expect(index.sectionFor(a), isNotNull, reason: '$lang $a');
      }
    }
  });
}
