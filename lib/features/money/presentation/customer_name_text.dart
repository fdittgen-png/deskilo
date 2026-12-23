// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the pages of the money call a customer: the shared text for a name, and
// the same for a billing record.
import '../../../core/l10n/customer_name_text.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/billing_customer.dart';

export '../../../core/l10n/customer_name_text.dart';

/// What lists and headings call [party].
String billingPartyNameText(AppLocalizations l10n, BillingParty party) => customerNameText(l10n, party.displayName);
