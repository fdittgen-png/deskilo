// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5852 -- how long a form on the shared tablet waits for the person who opened it. Whoever comes next finds the start page,
// not the choices of the one before.
//
// Pure Dart.
library;

import '../../../core/settings/setting_defaults.g.dart';
import '../../../core/settings/settings.dart';

const _quietKey = 'kiosk.form_quiet_seconds';
const _answerKey = 'kiosk.form_answer_seconds';

/// The time without a touch after which the form asks, and the time it then waits for an answer.
class FormPatience {
  const FormPatience({
    this.quiet = const Duration(seconds: SettingDefaults.kioskFormQuietSeconds),
    this.answer = const Duration(seconds: SettingDefaults.kioskFormAnswerSeconds),
  });

  /// What the business set; each time has its default while [settings] are not read and on a server that does not know it.
  factory FormPatience.of(SettingsSet? settings) {
    Duration? set(String key) =>
        settings != null && settings.definitions.containsKey(key) ? settings.read<Duration>(key) : null;
    return FormPatience(quiet: set(_quietKey) ?? defaults.quiet, answer: set(_answerKey) ?? defaults.answer);
  }

  /// What a shared tablet uses when the business set nothing.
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
