// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5852 -- how long a form on the shared tablet waits for the person who opened it. Whoever comes next finds the start page,
// not the choices of the one before.
//
// Pure Dart.
library;

/// The time without a touch after which the form asks, and the time it then waits for an answer.
class FormPatience {
  const FormPatience({
    this.quiet = const Duration(seconds: 60),
    this.answer = const Duration(seconds: 15),
  });

  /// What a shared tablet uses.
  static const defaults = FormPatience();

  /// How much longer the count runs for somebody who asks for more time.
  static const _more = 5;

  final Duration quiet;
  final Duration answer;

  /// For somebody who needs longer.
  FormPatience get longer => FormPatience(quiet: quiet * _more, answer: answer);

  /// The time to answer; whoever has the question read out to them gets as long as the form was quiet.
  Duration answerFor({required bool readOut}) => readOut ? quiet : answer;
}
