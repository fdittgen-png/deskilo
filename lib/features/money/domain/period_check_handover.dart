// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The check of a period as the hand-over to the accountant asks for it: what stops the file, what the person has to
// accept with a tick, and the file that goes into the folder and says what was known when it was sent.
import 'dart:convert';

import 'period_check.dart';

/// What the hand-over asks of the person before the file can be saved.
enum HandoverCheckAsk {
  /// Nothing: the period adds up.
  nothing,

  /// A tick: there are differences, and they may be sent on.
  acceptDifferences,

  /// The check again: a part has no answer, or nothing was read.
  runAgain,
}

/// One check, or the failure to read one, weighed for the hand-over. A document that never went out is no difference
/// here: sending it is what the person is about to do.
class HandoverCheck {
  const HandoverCheck(this.check);

  /// Null when the check could not be read.
  final PeriodCheck? check;

  /// How many documents go out for the first time.
  int get firstTime =>
      _exports.where((d) => d.reason == PeriodCheckReason.neverExported).length;

  List<PeriodCheckFinding> get _exports =>
      check?.section(PeriodCheckPart.exports).differences ?? const [];

  /// The differences of [part] that count here.
  List<PeriodCheckFinding> differencesOf(PeriodCheckPart part) => [
    for (final d
        in check?.section(part).differences ?? const <PeriodCheckFinding>[])
      if (d.reason != PeriodCheckReason.neverExported) d,
  ];

  /// How many differences count here.
  int get differenceCount => PeriodCheckPart.values.fold(
    0,
    (sum, part) => sum + differencesOf(part).length,
  );

  /// What the person has to do before Save.
  HandoverCheckAsk get ask => switch (check?.verdict) {
    null || PeriodCheckVerdict.notChecked => HandoverCheckAsk.runAgain,
    PeriodCheckVerdict.differences when differenceCount > 0 =>
      HandoverCheckAsk.acceptDifferences,
    PeriodCheckVerdict.differences ||
    PeriodCheckVerdict.clean ||
    PeriodCheckVerdict.cleanExportsNotLogged => HandoverCheckAsk.nothing,
  };
}

/// The name of the check's file in the folder for the accountant.
const String periodCheckFileName = 'period-check.json';

/// The file about [handover] that travels with the export: what the check said, what the person accepted
/// ([sentWithDifferences], or [sentWithoutCompleteCheck] when no complete answer could be had), and the answer itself.
/// The server's English sentences stay out of it; its codes stay in.
String periodCheckFile(
  HandoverCheck handover, {
  required bool sentWithDifferences,
  required bool sentWithoutCompleteCheck,
}) {
  final check = handover.check;
  return const JsonEncoder.withIndent('  ').convert({
    'format': 'deskilo-period-check',
    'version': 1,
    'result': switch (check?.verdict) {
      null => 'not_read',
      PeriodCheckVerdict.clean => 'clean',
      PeriodCheckVerdict.cleanExportsNotLogged => 'clean_exports_not_logged',
      PeriodCheckVerdict.notChecked => 'not_checked',
      PeriodCheckVerdict.differences =>
        handover.differenceCount > 0 ? 'differences' : 'clean_first_export',
    },
    'differences': handover.differenceCount,
    'documents_sent_for_the_first_time': handover.firstTime,
    'sent_with_differences': sentWithDifferences,
    'sent_without_complete_check': sentWithoutCompleteCheck,
    if (check != null) 'check': _withoutSentences(check.answer),
  });
}

/// [value] without the English sentences of the server: the detail of a standing check, and the reason of a part that
/// could not be read (its code stays).
Object? _withoutSentences(Object? value) => switch (value) {
  final Map<Object?, Object?> map => {
    for (final e in map.entries)
      if (e.key != 'detail' && !(e.key == 'reason' && map.containsKey('code')))
        '${e.key}': _withoutSentences(e.value),
  },
  final List<Object?> list => [for (final v in list) _withoutSentences(v)],
  _ => value,
};
