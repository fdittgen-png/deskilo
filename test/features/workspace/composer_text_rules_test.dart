// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the composer's text rules, apart from its state.
import 'package:deskilo/features/workspace/presentation/widgets/member_note_composer/composer_text_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('a token goes in at the caret, never glued to a word', () {
    test('at the end of a word: a space before and after', () {
      expect(textWithToken('see', start: null, end: null, token: '[res:1|x]'), (text: 'see [res:1|x] ', caret: 14));
    });
    test('into an empty field: no leading space', () {
      expect(textWithToken('', start: null, end: null, token: '@Ana'), (text: '@Ana ', caret: 5));
    });
    test('in the middle, before a space: none doubled', () {
      expect(textWithToken('a b', start: 1, end: 1, token: 'T'), (text: 'a T b', caret: 3));
    });
    test('over a selection: the selection is replaced', () {
      expect(textWithToken('a XX b', start: 2, end: 4, token: 'T'), (text: 'a T b', caret: 3));
    });
  });

  test('the counter shows only in the compact composer, near the limit (#821)', () {
    expect(counterShown(compact: true, left: 100, from: 100), isTrue);
    expect(counterShown(compact: true, left: 101, from: 100), isFalse);
    expect(counterShown(compact: false, left: 3, from: 100), isFalse);
  });
}
