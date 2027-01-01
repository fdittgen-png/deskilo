// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The number of a failure: what a person reads out when they ask for help, and what its line in the log is found by.
// It says nothing by itself: it is drawn, never made from an account, a business or a value. Where a server function
// failed and named the number of its own log line, that one is taken, so both logs are searched with the same word.
import 'dart:math' show Random;

import '../failure/app_failure.dart';

/// The numbers given so far, each for as long as its error is held by somebody.
final _given = Expando<String>('support number');

/// The characters of a number: none that is mistaken for another when it is read out or copied by hand.
const _characters = '23456789abcdefghjkmnpqrstuvwxyz';
const _length = 8;
final _random = Random();

/// The failure whose sentence is being said right now ([sayingOf]).
Object? _said;

/// What was caught first: a failure converted on its way to the screen is the one the log already knows.
Object _first(Object error) => switch (error) {
  AppFailure(:final cause?) => _first(cause),
  _ => error,
};

/// Whether a number can be kept with [error]: a bare value is no failure of its own.
bool _keeps(Object error) => error is! String && error is! num && error is! bool && error is! Record;

/// Gives [error] its number, or keeps the one it has. [server] is the number a server function named for it.
String? giveSupportNumber(Object error, {String? server}) {
  final first = _first(error);
  if (!_keeps(first)) return null;
  return _given[first] ??=
      server ?? [for (var i = 0; i < _length; i++) _characters[_random.nextInt(_characters.length)]].join();
}

/// The number [error] was recorded under, or null when no log holds it.
String? supportNumberOf(Object? error) {
  if (error == null) return null;
  final first = _first(error);
  return _keeps(first) ? _given[first] : null;
}

/// [words] for [error]: a sentence made in there that has no cause to name can name the number instead
/// ([supportNumberSaid]). It holds for this call only, so no sentence ever carries the number of another failure.
T sayingOf<T>(Object error, T Function() words) {
  final before = _said;
  _said = error;
  try {
    return words();
  } finally {
    _said = before;
  }
}

/// The number of the failure whose sentence is being said, or null outside of [sayingOf].
String? get supportNumberSaid => supportNumberOf(_said);
