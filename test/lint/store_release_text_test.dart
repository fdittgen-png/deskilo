// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The App Store takes at most 4,000 characters of "What's new". Every item that
// a user notices adds a sentence to that text, in five languages, so the limit
// here is lower: a branch that adds one more sentence still fits.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The most characters a release text may have; the store itself takes 4,000.
const _limit = 3800;

/// The folders of the five languages, named as the store names them.
const _languages = ['de-DE', 'en-GB', 'es-ES', 'fr-FR', 'it'];

void main() {
  test('the release text of the App Store leaves room for the next sentence', () {
    final tooLong = <String>[];
    for (final language in _languages) {
      final text = File('fastlane/metadata/ios/$language/release_notes.txt')
          .readAsStringSync()
          .trim();
      if (text.runes.length > _limit) {
        tooLong.add('$language: ${text.runes.length} characters');
      }
    }
    expect(
      tooLong,
      isEmpty,
      reason:
          'At most $_limit characters. Shorten the text in all five languages to about 2,500: keep what a user '
          'notices first and what they have to do, sum up small repairs in one sentence, say the same in every language.',
    );
  });
}
