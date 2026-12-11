// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4800 -- why the studio's change was not made: the reason the screen words, and the server's refusal itself, so a rule
// of the server (a DKO code, a feature switched off) is said in its own words instead of "It could not be saved".
import 'package:meta/meta.dart' show immutable;

@immutable
final class SessionRefused<R extends Enum> {
  const SessionRefused(this.reason, [this.error]);

  final R reason;

  /// The server's refusal, when there was one to word.
  final Object? error;
}
