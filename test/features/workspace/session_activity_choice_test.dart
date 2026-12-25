// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The names under which the ticked kinds of activity are saved: a starter category that shares its name with one of another
// kind says its kind behind it, and what was sent once keeps its name until its answer is certain.
import 'package:deskilo/features/workspace/domain/session_activity_choice.dart';
import 'package:flutter_test/flutter_test.dart';

/// The names of the registry's own keys, and a kind behind them in brackets.
final ActivityBoxWords _words = (
  name: (box) => box.starter ?? box.variant,
  nameWithKind: (box) => '${box.starter} (${box.variant})',
);

const ActivityBox _languages = (variant: 'languages', starter: null);
const ActivityBox _lessons = (variant: 'languages', starter: 'beginners');
const ActivityBox _martial = (variant: 'martial_arts', starter: null);
const ActivityBox _fighters = (variant: 'martial_arts', starter: 'beginners');

/// A choice with [ticked] ticked.
SessionActivityChoice _choice(List<ActivityBox> ticked) {
  final choice = SessionActivityChoice();
  ticked.forEach(choice.toggle);
  return choice;
}

void main() {
  test('a name held by a category of another kind, or of none, gets the kind behind it', () {
    final choice = _choice([_martial, _fighters]);
    expect(choice.nameOf(_fighters, const [], _words), 'beginners');
    for (final variant in ['languages', null]) {
      expect(choice.nameOf(_fighters, [(name: ' Beginners ', variant: variant)], _words), 'beginners (martial_arts)');
    }
    expect(choice.nameOf(_martial, const [(name: 'martial_arts', variant: null)], _words), 'martial_arts', reason: 'a kind');
  });

  test('of two boxes of one name the one saved first has it', () {
    final choice = _choice([_martial, _fighters, _languages, _lessons]);
    expect(choice.toMake, [_languages, _lessons, _martial, _fighters]);
    expect(choice.nameOf(_lessons, const [], _words), 'beginners');
    expect(choice.nameOf(_fighters, const [], _words), 'beginners (martial_arts)');
    choice.toggle(_lessons);
    expect(choice.nameOf(_fighters, const [], _words), 'beginners');
  });

  test('a name that would be longer than a category can have stays as it is', () {
    final ActivityBoxWords words = (name: _words.name, nameWithKind: (box) => 'x' * (longestCategoryName + 1));
    expect(_choice([_fighters]).nameOf(_fighters, const [(name: 'beginners', variant: null)], words), 'beginners');
    final ActivityBoxWords fits = (name: _words.name, nameWithKind: (box) => 'x' * longestCategoryName);
    expect(_choice([_fighters]).nameOf(_fighters, const [(name: 'beginners', variant: null)], fits), hasLength(40));
  });

  test('a category of the same kind with either name stands as there', () {
    final choice = _choice([_fighters]);
    for (final name in ['Beginners', 'Beginners (martial_arts)']) {
      final held = [(name: name, variant: 'martial_arts'), (name: 'beginners', variant: 'languages')];
      expect(choice.isThere(_fighters, held, _words), isTrue, reason: name);
      expect(choice.nameOf(_fighters, held, _words).toLowerCase(), name.toLowerCase());
    }
    expect(choice.isThere(_fighters, const [(name: 'beginners', variant: 'languages')], _words), isFalse);
    expect(choice.isThere(_martial, const [(name: 'Karate', variant: 'martial_arts')], _words), isTrue, reason: 'a kind');
  });

  test('a name that was sent is sent again after a lost answer, whatever is ticked meanwhile', () {
    final choice = _choice([_martial, _fighters]);
    final sent = choice.nameOf(_fighters, const [], _words);
    final request = choice.requestIdOf(_fighters, sent);
    choice
      ..refused(_fighters, 'no connection', forGood: false)
      ..toggle(_languages)
      ..toggle(_lessons);
    expect(choice.nameOf(_fighters, const [], _words), sent);
    expect(choice.requestIdOf(_fighters, choice.nameOf(_fighters, const [], _words)), request);
    expect(choice.nameOf(_lessons, const [], _words), 'beginners (languages)', reason: 'the sent name may be there');
  });

  test('a name that was refused for good may be another at the next try', () {
    final choice = _choice([_fighters]);
    final request = choice.requestIdOf(_fighters, 'beginners');
    choice.refused(_fighters, 'taken', forGood: true);
    final next = choice.nameOf(_fighters, const [(name: 'Beginners', variant: null)], _words);
    expect(next, 'beginners (martial_arts)');
    expect(choice.requestIdOf(_fighters, next), isNot(request));
  });

  test('a kind that was refused is not there because one of its starter categories is', () {
    final choice = _choice([_languages, _lessons])
      ..refused(_languages, 'taken', forGood: true)
      ..made(_lessons);
    const held = [(name: 'beginners', variant: 'languages')];
    expect(choice.isThere(_languages, held, _words), isFalse);
    expect(choice.isThere(_lessons, held, _words), isTrue);
    choice.toggle(_languages);
    expect(choice.isThere(_languages, held, _words), isTrue, reason: 'no longer asked for: the business gives languages');
  });
}
