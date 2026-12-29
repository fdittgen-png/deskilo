// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3380 — the words of a SAF-T refusal. A Polish gap is structured data
// (code, field, subject, limit); every sentence comes from the ARB catalogue,
// so no English clause reaches a translated message.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../../l10n/app_localizations.dart';
import '../../../l10n/dictionary_labels.dart';

/// Why no SAF-T file was made: every one of [gaps], and once what the person can do where the country's official list
/// has no account. Not where [standardsAsked]: there the person types that account.
String safTRefusalText(AppLocalizations l10n, List<SafTGap> gaps, {required bool standardsAsked}) {
  final named = gaps.map((g) => safTGapText(l10n, g)).join('; ');
  final noPlace = !standardsAsked && gaps.any((g) => g.kind == SafTGapKind.standardAccount);
  return noPlace ? l10n.journalSafTNoStandardAccount(named) : l10n.journalSafTRefused(named);
}

/// One refusal reason of [gap], in the language of [l10n].
@visibleForTesting
String safTGapText(AppLocalizations l10n, SafTGap gap) {
  final polish = gap.polish;
  if (polish == null) return l10n.saftGap(gap.kind.name, gap.subject);
  final field = polish.field;
  return l10n.jpkKrPdGap(
    polish.code.name,
    field == null ? '' : l10n.jpkKrPdField(field.name),
    polish.subject.isEmpty ? '' : ' (${polish.subject})',
    '${polish.limit}',
  );
}
