// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a period a contract expects: "Rent of January".
import '../../../../core/i18n/app_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bank/bank_expected.dart';
import '../../domain/premises_lease.dart' show LeaseTermKind;
import 'premises_lease_term_dialogs.dart' show leaseTermKindLabel;

/// What [e] is for its month: "Rent of January".
String expectedPeriodText(AppLocalizations l10n, AppFormat format, ExpectedOccurrence e) {
  final kind = e.termKind;
  final what = kind == null || (kind == LeaseTermKind.other && e.label.isNotEmpty)
      ? e.label
      : leaseTermKindLabel(l10n, kind);
  return l10n.bankOutExpectedPeriod(what, format.dates(DateShape.month).format(e.dueOn));
}

/// What one bill for all of [periods] is called: "Rent of January, Service charge advance of January".
String expectedPeriodsText(AppLocalizations l10n, AppFormat format, List<ExpectedOccurrence> periods) =>
    [for (final o in periods) expectedPeriodText(l10n, format, o)].join(', ');
