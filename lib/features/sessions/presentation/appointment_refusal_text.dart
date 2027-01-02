// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a refused booking of an appointment says to the person who books.
import '../../../core/trace/refusal_text.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/application/issue_standalone_invoice.dart' show standaloneRefusalKeys;
import '../../money/presentation/widgets/invoice_missing_sales_tax.dart' show invoiceMissingLabel;

/// Why an appointment was not booked or moved. Where the invoice of its deposit could not be issued the text names what that
/// invoice lacks; every other refusal has its own words.
String appointmentRefusalText(AppLocalizations l10n, Object error) {
  final missing = standaloneRefusalKeys(error).map((key) => invoiceMissingLabel(l10n, key)).join(', ');
  return missing.isEmpty ? knownRefusalText(l10n, error) ?? l10n.sessionBookingFailed : l10n.appointmentCannotInvoice(missing);
}
