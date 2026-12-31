// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2495 — which features the active workspace has switched on, as core
// areas (help, privacy) need to know it: by their keys, not by the
// workspace feature's enum. The workspace feature supplies the set and the
// composition root puts it in its scope's overrides; until then the set is
// unknown (null) and every question is answered with the feature's
// registry default, which the caller states.
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The keys (`WorkspaceFeature.dbKey`) of the enabled features; null until
/// wired by the composition root.
final enabledFeatureKeysProvider = Provider<Set<String>?>((ref) => null);

/// Whether [key] is on: the wired set's answer, or [byDefault] while the
/// set is unknown.
bool featureOn(Set<String>? keys, String key, {required bool byDefault}) =>
    keys?.contains(key) ?? byDefault;

/// The keys core asks about by name. A test pins each to its feature.
const String formHelpHintsKey = 'formHelpHints';
const String recordingPrivacyKey = 'recordingPrivacy';
const String demoModeKey = 'demoMode';

/// #2376 — the money feature offers the books printed from the postings
/// only where the space keeps a book.
const String accountingBookKey = 'accountingBook';

/// A supplier's bill in another currency than the space's, with the
/// exchange rate recorded on it.
const String foreignCurrencyPurchasesKey = 'foreignCurrencyPurchases';

/// #3294 — the purchase figures; with them a bill names the item it bought.
const String purchaseAnalyticsKey = 'purchaseAnalytics';

/// The accounting systems the books go to, and the transfers that carried
/// them.
const String accountingConnectorsKey = 'accountingConnectors';

/// #4532 -- the export profiles that keep the DATEV numbers between runs.
const String accountingExportProfilesKey = 'accountingExportProfiles';

/// #4534 -- the data stores and retention policies a business keeps on record.
const String privacyRecordsKey = 'privacyRecords';

/// #4533 -- who files a VAT return, dated per country, and frozen on each return.
const String vatFilingProfilesKey = 'vatFilingProfiles';

/// #2377 — the book periods and the export log: with the accounting
/// systems, what makes the server log a file handed out.
const String accountingPeriodsKey = 'accountingPeriods';

/// #3307 — the purchase orders to the suppliers.
const String purchaseOrdersKey = 'purchaseOrders';

/// A place of the business rented out to a customer.
const String spaceRentalKey = 'spaceRental';

/// The customers a business bills who are no members.
const String billingCustomersKey = 'billingCustomers';

/// A desk, a room or a floor booked as a whole.
const String wholePlaceBookingKey = 'levelBooking';
