// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4371 -- the French till journal's refusals with their words, registered with
// the core table (lib/core/trace/feature_refusals.dart) at start:
//   DKL17                 the journal, its keys and its totals are kept as written;
//   DKL01 `adapter_off`   under the French register obligation the till does nothing
//                         with the journal off: it says where to turn it on;
//   DKL14 `journal_off`, `unsigned`, `period`, `day_open`, `months_open`, `year_overlap`  a month or year that cannot
//                         be closed (#4929: its days, its months, a fiscal year overlapping one closed).
// Any other reason of DKL01 or DKL14 keeps the counter's own words.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/codes/dk_code.dart';
import '../../../core/trace/feature_refusals.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../l10n/app_localizations.dart';

/// Registers the till journal's words.
void registerTillJournalRefusals() =>
    FeatureRefusals.register(_tillJournalWords);

String? _tillJournalWords(AppLocalizations l10n, String code, String? details) {
  if (code == DkCode.dkl17) return l10n.tillJournalKept;
  if (code != DkCode.dkl01 && code != DkCode.dkl14) return null;
  final detail = _detail(details);
  return switch ((code, detail?.stringOrNull('reason'))) {
    (DkCode.dkl01, 'adapter_off') ||
    (DkCode.dkl14, 'journal_off') => l10n.tillJournalOff,
    (DkCode.dkl14, 'unsigned') => l10n.tillJournalUnsigned(
      detail?.intOrNull('entries') ?? 0,
    ),
    (DkCode.dkl14, 'period') => l10n.tillJournalPeriodInvalid,
    (DkCode.dkl14, 'day_open') => l10n.tillJournalDayOpen(detail?.intOrNull('sessions') ?? 0),
    (DkCode.dkl14, 'months_open') => l10n.tillJournalMonthsOpen(detail?.intOrNull('months') ?? 0),
    (DkCode.dkl14, 'year_overlap') => l10n.tillJournalYearOverlap,
    _ => null,
  };
}

JsonReader? _detail(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  try {
    return JsonReader.of(jsonDecode(raw), context: 'till_journal_refusal');
  } on Object catch (e, st) {
    // a detail that is not our JSON is no hint: the counter's words stand
    TraceLogger.instance.warn(
      'money',
      'a till journal refusal detail is not readable',
      error: e,
      stackTrace: st,
    );
    return null;
  }
}
