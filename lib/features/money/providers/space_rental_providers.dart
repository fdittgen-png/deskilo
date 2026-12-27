// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690, #4720 -- the places' rate cards, the quote of a rental, and the commands that set them and rent a place out.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRegime, vatPercentAt, vatRegimeFromWire;
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/features/enabled_feature_keys.dart';
import '../../../core/time/business_day.dart';
import '../application/space_rentals.dart';
import '../data/supabase_space_rental_repository.dart';
import '../domain/rental_price.dart';
import '../domain/space_rental.dart';
import 'credit_providers.dart';
import 'money_providers.dart' show taxReportingRepositoryProvider;
import 'money_workspace_seam.dart' show myWorkspacesProvider;

final spaceRentalRepositoryProvider = Provider<SpaceRentalRepository>(
  (ref) => SupabaseSpaceRentalRepository(ref.watch(moneyClientProvider)),
);

/// Whether the business rents places out to customers at all: the rental and the billing customers are both switched on.
final rentsToCustomersProvider = Provider<bool>((ref) {
  final keys = ref.watch(enabledFeatureKeysProvider);
  return featureOn(keys, spaceRentalKey, byDefault: false) && featureOn(keys, billingCustomersKey, byDefault: false);
});

/// Pricing and renting out places.
final spaceRentalsProvider = Provider<SpaceRentals>((ref) => SpaceRentals(ref.watch(spaceRentalRepositoryProvider)));

/// Every rate-card line of the business's places.
final spaceRentalLinesProvider = FutureProvider.autoDispose.family<List<PriceRuleLine>, String>(
  (ref, workspaceId) => ref.watch(spaceRentalRepositoryProvider).lines(workspaceId),
  retry: (_, _) => null,
  name: 'spaceRentalLinesProvider',
);

/// The places that take their parent's prices while they have none.
final spaceRentalFallbacksProvider = FutureProvider.autoDispose.family<Set<String>, String>(
  (ref, workspaceId) => ref.watch(spaceRentalRepositoryProvider).fallbacks(workspaceId),
  retry: (_, _) => null,
  name: 'spaceRentalFallbacksProvider',
);

/// Opens the rental prices of a place, in the business's currency.
typedef OpenPlaceRateCard =
    Future<void> Function(BuildContext context, String workspaceId, RentalPlace place, {required String currency});

/// How a place's rental prices are opened: the rate cards' own task, which the app puts here for whoever prices the places.
/// Null for everyone else, who is then offered no way to it.
final openPlaceRateCardProvider = Provider<OpenPlaceRateCard?>((ref) => null);

/// How the rented rooms are opened, where a floor is marked as rented or own and a room's lease is recorded: the app puts it
/// here for whoever manages them. Null for everyone else, who is then offered no way there.
final openRentedRoomsProvider = Provider<Future<void> Function(BuildContext context, String workspaceId)?>((ref) => null);

/// What a rental would cost, and by which line: the server's one quote.
final _rentalQuoteProvider = FutureProvider.autoDispose
    .family<RentalQuote?, ({String workspaceId, RentalPlace place, DateTime from, DateTime to, PriceUnit? unit})>(
  (ref, ask) => ref
      .watch(spaceRentalRepositoryProvider)
      .quote(ask.workspaceId, ask.place, ask.from, ask.to, unit: ask.unit),
  retry: (_, _) => null,
  name: '_rentalQuoteProvider',
);

/// The VAT a rental starting on a day is booked with, in percent: the business's standard rate in force that day, read from
/// the rates the server itself books with; zero for a business that charges no VAT.
final _rentalVatPercentProvider = FutureProvider.autoDispose.family<double, ({String workspaceId, DateTime day})>((
  ref,
  ask,
) async {
  final taxes = ref.watch(taxReportingRepositoryProvider);
  final spaces = await ref.watch(myWorkspacesProvider.future);
  final business = spaces.where((w) => w.id == ask.workspaceId).firstOrNull;
  if (business == null || vatRegimeFromWire(business.vatRegime) != VatRegime.vatRegistered) return 0;
  final rates = await taxes.fetchVatRates(ask.workspaceId);
  final standard = rates.where((r) => r.isDefault && r.active).firstOrNull;
  return standard == null ? 0 : vatPercentAt(rates, standard.id, ask.day) ?? 0;
}, retry: (_, _) => null, name: '_rentalVatPercentProvider');

/// What a rental is charged with its VAT: one answer, so that a rate that could not be read is a price that could not be
/// read, never an amount without its VAT.
final rentalPriceProvider = FutureProvider.autoDispose.family<RentalPrice, RentalPriceAsk>((ref, ask) async {
  final vat = ref.watch(_rentalVatPercentProvider(_vatAsk(ask)).future);
  final quotes = [for (final p in ask.places) ref.watch(_rentalQuoteProvider(ask.quoteOf(p)).future)];
  // waited for together: the first failure is this price's own, the others are not left unheard
  await Future.wait<Object?>([vat, ...quotes]);
  return RentalPrice(
    quotes: [for (final (i, p) in ask.places.indexed) (place: p, quote: await quotes[i])],
    vatPercent: await vat,
  );
}, retry: (_, _) => null, name: 'rentalPriceProvider');

/// The dates of a repeated rental before it is booked: free or taken, with their amounts.
final rentalSeriesDatesProvider = FutureProvider.autoDispose.family<RentalSeriesDates, RentalSeriesAsk>(
  (ref, ask) => (ref.watch(spaceRentalRepositoryProvider) as RentalSeriesRepository).seriesDates(ask),
  retry: (_, _) => null,
  name: 'rentalSeriesDatesProvider',
);

/// The day the server reads the VAT rate of: the start's, on the business's calendar.
({String workspaceId, DateTime day}) _vatAsk(RentalPriceAsk ask) =>
    (workspaceId: ask.workspaceId, day: businessDateOf(ask.from, ask.timezone));

/// Reads the price of [ask] again: its quotes and its VAT rate.
void readRentalPriceAgain(WidgetRef ref, RentalPriceAsk ask) {
  ref.invalidate(_rentalVatPercentProvider(_vatAsk(ask)));
  for (final place in ask.places) {
    ref.invalidate(_rentalQuoteProvider(ask.quoteOf(place)));
  }
}
