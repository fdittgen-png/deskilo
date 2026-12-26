// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690, #4720 -- renting out a space: a place's rate card set as a task (lines by unit and band, bands that overlap
// said before they are asked, a seat taking its table's prices); "Rent out" names a billing customer and a length, shows
// what it is charged by which line, and rents the place; a free span is charged the cheapest total; a rental's refusals
// are said in their words; the button is offered only with the rental and the billing customers on, to who manages
// billing.
import 'package:deskilo/app/space_rental/rate_card_access.dart';
import 'package:deskilo/app/space_rental/rate_card_task.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/space_rental_repository.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:deskilo/features/money/presentation/rental/rental_words.dart' as words;
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/space_rental_providers.dart';
import 'package:deskilo/features/reservations/presentation/widgets/space_rent_out.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';

final _en = AppLocalizationsEn();
const _lumi = BillingParty(subjectId: 'c-1', revision: 1, draft: BillingPartyDraft(company: 'Atelier Lumi'));
const _gone = BillingParty(subjectId: 'c-2', revision: 1, draft: BillingPartyDraft(company: 'Old Tenant'), archived: true);
const _business = (id: 'ws-1', name: 'Atelier', timezone: 'UTC', currency: 'EUR', granularity: null, hours: WorkHours.defaults);
const _office = (kind: RentalPlaceKind.office, id: 'o-1');
const _desk = (kind: RentalPlaceKind.desk, id: 'd-1');
const _seat = (kind: RentalPlaceKind.seat, id: 's-1');

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

PriceRuleLine _line(RentalPlace place, PriceUnit unit, int cents, {int from = 1, int? to}) =>
    PriceRuleLine(place: place, unit: unit, fromUnits: from, toUnits: to, priceMinor: cents);

/// Rentals whose server stops, or goes away in, one of a rate card's writes.
class _Rentals extends FakeSpaceRentalRepository {
  _Rentals({super.parentOf});

  /// The code the lines of a practitioner's card, or of any card, fail with; null: they are saved.
  String? practitionerLines, anyLines;

  /// The code the choice to take the parent's prices fails with; null: it is saved.
  String? fallback;

  /// Fails with [code], when there is one.
  void _fail(String? code) {
    if (code != null) throw PostgrestException(message: 'no', code: code);
  }

  @override
  Future<void> setLines(String workspaceId, RentalPlace place, List<PriceRuleLine> lines, {String? practitionerId}) async {
    _fail(practitionerId == null ? anyLines : practitionerLines);
    return super.setLines(workspaceId, place, lines, practitionerId: practitionerId);
  }

  @override
  Future<void> setFallback(String workspaceId, RentalPlace place, {required bool on}) async {
    _fail(fallback);
    return super.setFallback(workspaceId, place, on: on);
  }
}

/// A page with one button that opens [open]; the providers of the rental around it. The office is priced by the hour
/// and the day, the table by the day in two bands; the seat has no lines and belongs to the table.
Future<_Rentals> _pump(
  WidgetTester tester,
  Future<Object?> Function(BuildContext context) open, {
  Set<WorkspaceFeature> features = const {WorkspaceFeature.spaceRental, WorkspaceFeature.billingCustomers},
  Set<WorkspacePermission> rights = const {WorkspacePermission.manageBilling},
  Widget? child,
}) async {
  final rentals = _Rentals(parentOf: (p) => p.id == _seat.id ? _desk : null);
  await rentals.setLines('ws-1', _office, [_line(_office, PriceUnit.hour, 3000), _line(_office, PriceUnit.day, 15000)]);
  await rentals.setLines('ws-1', _desk, [
    _line(_desk, PriceUnit.day, 4500, to: 4),
    _line(_desk, PriceUnit.day, 4000, from: 5),
  ]);
  tester.view.physicalSize = const Size(1440, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(),
        spaceRentalRepositoryProvider.overrideWithValue(rentals),
        billingCustomersReadableProvider.overrideWithValue(true),
        billingCustomersProvider.overrideWith((ref, _) async => const [_lumi, _gone]),
        billingCustomersWithOneTimeProvider.overrideWith((ref, _) async => const [_lumi, _gone]),
        enabledFeaturesSyncProvider.overrideWithValue(features),
        myPermissionsProvider.overrideWithValue(rights),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                FilledButton(key: const ValueKey('open'), onPressed: () => open(context), child: const Text('open')),
                ?child,
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await _frames(tester);
  return rentals;
}

Future<void> _pickCustomer(WidgetTester tester) async {
  await tester.tap(_key('space-rent-out-customer'));
  await _frames(tester);
  expect(find.text('Old Tenant'), findsNothing, reason: 'an archived customer is not offered');
  await tester.tap(find.text('Atelier Lumi').last);
  await _frames(tester);
}

void main() {
  testWidgets('a place rented as picked is charged the cheapest total of its prices', (tester) async {
    final rentals = await _pump(
      tester,
      (context) => RentOutTask(
        business: _business,
        place: _office,
        title: 'Studio',
        startsAt: DateTime.utc(2026, 12, 12, 8),
        endsAt: DateTime.utc(2026, 12, 12, 18),
      ).open(context),
    );
    await tester.tap(_key('open'));
    await _frames(tester);
    expect(find.text(_en.spaceRentalTaskTitle('Studio')), findsOneWidget);
    expect(find.text(_en.spaceRentalAmount('1 × day · €150.00', '€150.00')), findsOneWidget);
    await tester.tap(_key('space-rent-out-confirm'));
    await _frames(tester);
    expect(rentals.rentals, isEmpty, reason: 'no customer chosen yet');
    await _pickCustomer(tester);
    await tester.tap(_key('space-rent-out-confirm'));
    await _frames(tester);
    expect(rentals.rentals.single.customerId, 'c-1');
    expect(rentals.rentals.single.amountCents, 15000, reason: 'the day is cheaper than ten hours');
    expect(find.text(_en.spaceRentalDone('Atelier Lumi')), findsOneWidget);
  });

  testWidgets('a table rented for a length of days: where it ends, the line used, and its charge', (tester) async {
    final rentals = await _pump(
      tester,
      (context) => RentOutTask(
        business: _business,
        place: _desk,
        title: 'Team desk',
        startsAt: DateTime.utc(2026, 12, 14, 9),
        endsAt: DateTime.utc(2026, 12, 14, 12),
      ).open(context),
    );
    await tester.tap(_key('open'));
    await _frames(tester);
    await tester.tap(_key('space-rent-out-unit'));
    await _frames(tester);
    await tester.tap(find.text(_en.roomOfferUnitDay).last);
    await _frames(tester);
    await tester.enterText(_key('space-rent-out-count'), '6');
    await _frames(tester);
    expect(find.text(_en.spaceRentalAmount('6 × day · €40.00', '€240.00')), findsOneWidget,
        reason: 'six days fall in the second band');
    await _pickCustomer(tester);
    await tester.tap(_key('space-rent-out-confirm'));
    await _frames(tester);
    final rented = rentals.rentals.single;
    expect((rented.place, rented.amountCents, rented.endsAt), (_desk, 24000, DateTime.utc(2026, 12, 20)));
  });

  testWidgets('a seat without prices is charged by its table\'s, only once it takes them', (tester) async {
    final rentals = await _pump(
      tester,
      (context) => RentOutTask(
        business: _business,
        place: _seat,
        title: 'A1',
        startsAt: DateTime.utc(2026, 12, 14, 9),
        endsAt: DateTime.utc(2026, 12, 14, 17),
      ).open(context),
    );
    await tester.tap(_key('open'));
    await _frames(tester);
    expect(find.text(_en.spaceRentalNoFee), findsOneWidget);
    await rentals.setFallback('ws-1', _seat, on: true);
    final q = await rentals.quote('ws-1', _seat, DateTime.utc(2026, 12, 14, 9), DateTime.utc(2026, 12, 14, 17));
    expect((q?.owner, q?.amountMinor), (_desk, 4500));
  });

  testWidgets('a rate card is set as a task: lines by unit and band; bands that overlap are said first', (tester) async {
    final rentals = await _pump(
      tester,
      (context) => const RateCardTask(
        workspaceId: 'ws-1',
        currency: 'EUR',
        place: (
          place: _seat,
          name: 'A1',
          path: 'Rez › Studio › Team desk › A1',
          parent: (place: _desk, name: 'Team desk'),
        ),
        lines: [],
        fallback: false,
      ).open(context),
    );
    await tester.tap(_key('open'));
    await _frames(tester);
    for (var i = 0; i < 2; i++) {
      await tester.tap(_key('space-rental-add-line'));
      await _frames(tester);
    }
    await tester.enterText(_key('space-rental-line-0-to'), '4');
    await tester.enterText(_key('space-rental-line-0-price'), '20');
    await tester.enterText(_key('space-rental-line-1-from'), '3');
    await tester.enterText(_key('space-rental-line-1-price'), '18');
    await tester.tap(_key('space-rental-save'));
    await _frames(tester);
    expect(find.text(_en.spaceRentalBandsOverlap), findsOneWidget);
    expect(await rentals.lines('ws-1'), hasLength(4), reason: 'nothing was asked: only the office\'s two and the table\'s two');

    await tester.enterText(_key('space-rental-line-1-from'), '5');
    await tester.tap(_key('space-rental-fallback'));
    await _frames(tester);
    await tester.tap(_key('space-rental-save'));
    await _frames(tester);
    final saved = [
      for (final l in await rentals.lines('ws-1'))
        if (l.place == _seat) (l.unit, l.fromUnits, l.toUnits, l.priceMinor),
    ];
    expect(saved, [(PriceUnit.day, 1, 4, 2000), (PriceUnit.day, 5, null, 1800)]);
    expect(await rentals.fallbacks('ws-1'), {_seat.id});
    expect(find.text(_en.spaceRentalFeesSaved), findsOneWidget);
  });

  testWidgets('a studio room has a rate card for everyone and one for a practitioner; both are saved', (tester) async {
    const room = (kind: RentalPlaceKind.sessionRoom, id: 'r-1');
    final rentals = await _pump(
      tester,
      (context) => RateCardTask(
        workspaceId: 'ws-1',
        currency: 'EUR',
        place: const (place: room, name: 'Treatment room', path: 'Treatment room', parent: null),
        lines: [_line(room, PriceUnit.hour, 1800)],
        fallback: false,
        practitioners: const [(id: 'p-1', name: 'Emil')],
      ).open(context),
    );
    await tester.tap(_key('open'));
    await _frames(tester);
    expect(_key('space-rental-fallback'), findsNothing, reason: 'a room without prices takes those of its place anyway');
    await tester.enterText(_key('space-rental-line-0-price'), '20');
    await tester.tap(_key('space-rental-for'));
    await _frames(tester);
    await tester.tap(find.text('Emil').last);
    await _frames(tester);
    expect(_key('space-rental-line-0'), findsNothing, reason: 'Emil has no price of his own yet');
    await tester.tap(_key('space-rental-add-line'));
    await _frames(tester);
    await tester.enterText(_key('space-rental-line-0-price'), '15');
    await tester.tap(_key('space-rental-save'));
    await _frames(tester);
    final saved = [
      for (final l in await rentals.lines('ws-1'))
        if (l.place == room) (l.practitionerId, l.priceMinor),
    ];
    expect(saved, unorderedEquals([(null, 2000), ('p-1', 1500)]));
  });

  testWidgets('a rate card half saved is never said not saved: its lines stand when the server stops the rest', (tester) async {
    final rentals = await _pump(
      tester,
      (context) => RateCardTask(
        workspaceId: 'ws-1',
        currency: 'EUR',
        place: const (place: _seat, name: 'A1', path: 'A1', parent: (place: _desk, name: 'Team desk')),
        lines: [_line(_seat, PriceUnit.hour, 600)],
        fallback: false,
      ).open(context),
    );
    await tester.tap(_key('open'));
    await _frames(tester);
    // the first write itself is stopped: nothing of it stands
    rentals.anyLines = PgCode.queryCanceled;
    await tester.tap(_key('space-rental-save'));
    await _frames(tester);
    expect(find.text(_en.failureServerTooSlow), findsOneWidget);
    // the lines are saved, the second write is stopped
    rentals
      ..anyLines = null
      ..fallback = PgCode.queryCanceled;
    await tester.tap(_key('space-rental-save'));
    await _frames(tester);
    expect([for (final l in await rentals.lines('ws-1')) if (l.place == _seat) l.priceMinor], [600]);
    expect(find.text(_en.failureServerNoAnswer), findsOneWidget);
    expect(find.text(_en.failureServerTooSlow), findsNothing);
    // from now on a stopped first write no longer proves that nothing was saved
    rentals.anyLines = PgCode.queryCanceled;
    await tester.tap(_key('space-rental-save'));
    await _frames(tester);
    expect(find.text(_en.failureServerTooSlow), findsNothing);
    expect(find.text(_en.failureServerNoAnswer), findsOneWidget);
  });

  testWidgets('of several rate cards, one stopped after another was saved is never said not saved', (tester) async {
    const room = (kind: RentalPlaceKind.sessionRoom, id: 'r-1');
    final rentals = await _pump(
      tester,
      (context) => RateCardTask(
        workspaceId: 'ws-1',
        currency: 'EUR',
        place: const (place: room, name: 'Treatment room', path: 'Treatment room', parent: null),
        lines: [_line(room, PriceUnit.hour, 1800)],
        fallback: false,
        practitioners: const [(id: 'p-1', name: 'Emil')],
      ).open(context),
    );
    await tester.tap(_key('open'));
    await _frames(tester);
    await tester.tap(_key('space-rental-for'));
    await _frames(tester);
    await tester.tap(find.text('Emil').last);
    await _frames(tester);
    rentals.practitionerLines = PgCode.queryCanceled;
    await tester.tap(_key('space-rental-save'));
    await _frames(tester);
    expect([for (final l in await rentals.lines('ws-1')) if (l.place == room) l.priceMinor], [1800]);
    expect(find.text(_en.failureServerNoAnswer), findsOneWidget);
    expect(find.text(_en.failureServerTooSlow), findsNothing);
  });

  test('the rate cards open for who prices the places, or the rooms practitioners hire', () {
    bool on(WorkspaceFeature f) => f == WorkspaceFeature.sessionRoomHire;
    const both = {WorkspacePermission.manageServices, WorkspacePermission.viewFinances};
    expect(pricesHiredRooms(on, both), isTrue);
    for (final right in both) {
      expect(pricesHiredRooms(on, {right}), isFalse, reason: '${right.name} alone prices no room');
    }
    expect(pricesHiredRooms((_) => false, both), isFalse, reason: 'rooms are not hired out');
    expect(pricesPlaces(on, WorkspacePermission.values.toSet()), isFalse, reason: 'no place is rented out');
    expect(pricesPlaces(placeRentalFeatures.contains, {WorkspacePermission.manageBilling}), isTrue);
    bool withoutMoney(WorkspaceFeature f) => f != WorkspaceFeature.moneyTab;
    expect(pricesPlaces(withoutMoney, {WorkspacePermission.manageBilling}), isFalse, reason: 'a rent is money');
  });

  testWidgets('Rent out is shown only where the sheet offers it, for a place it knows', (tester) async {
    SpaceRentOutButton button({required bool offered, RentalPlace? place = _seat}) => SpaceRentOutButton(
      place: place,
      title: 'A1',
      initial: (start: DateTime.utc(2026, 12, 12, 8), end: DateTime.utc(2026, 12, 12, 18)),
      business: _business,
      offered: offered,
    );
    await _pump(tester, (_) async => null, child: button(offered: true));
    expect(_key('space-rent-out'), findsOneWidget);
    await _pump(tester, (_) async => null, child: button(offered: false));
    expect(_key('space-rent-out'), findsNothing);
    await _pump(tester, (_) async => null, child: button(offered: true, place: null));
    expect(_key('space-rent-out'), findsNothing);
  });

  test('a rental\'s refusals are said in their own words', () {
    String rentalRefusalText(AppLocalizations l10n, Refusal refusal) =>
        words.rentalRefusalText(l10n, refusal, place: 'Parking', format: const AppFormat(locale: 'en_GB', currencyCode: 'EUR'));
    expect(rentalRefusalText(_en, const Refusal(code: DkCode.dkk38)), _en.spaceRentalNoFee);
    expect(rentalRefusalText(_en, const Refusal(code: DkCode.dkk39)), _en.spaceRentalCustomerGone);
    expect(rentalRefusalText(_en, const Refusal(code: DkCode.dkk42)), _en.spaceRentalBandsOverlap);
    expect(rentalRefusalText(_en, const Refusal(code: DkCode.dkk37)), _en.bookingPlaceHoldsClass);
    expect(rentalRefusalText(_en, const Refusal(code: PgCode.exclusionViolation)), _en.spaceRentalTaken);
    // a rented floor: each of its five rules, and one this version does not know
    String floor(String details) => rentalRefusalText(_en, Refusal(code: DkCode.dkk48, details: details));
    expect(floor('{"reason": "whole_level"}'), _en.spaceRentalFloorWhole);
    expect(
      floor('{"reason": "not_leased"}'),
      'Parking stands on a floor you rent from someone else, and no active lease is recorded.',
    );
    expect(floor('{"reason": "not_yet_available", "date": "2027-04-10"}'), _en.spaceRentalLeaseStarts('Parking', '10 Apr 2027'));
    expect(floor('{"reason": "no_longer_available", "date": "2027-08-31"}'), _en.spaceRentalLeaseEnds('Parking', '31 Aug 2027'));
    expect(floor('{"reason": "not_open_to_customer"}'), _en.spaceRentalRoomNotOpen('Parking'));
    for (final unread in ['{"reason": "something_new"}', '{"reason": "not_yet_available"}', 'no details', '[]']) {
      expect(floor(unread), _en.spaceRentalLeaseRefuses('Parking'));
    }
  });

  test('a rate card\'s problems: a band, a price, an overlap', () {
    expect(rateCardProblem([_line(_desk, PriceUnit.day, 100, from: 3, to: 2)]), RateCardProblem.band);
    expect(rateCardProblem([_line(_desk, PriceUnit.day, 0)]), RateCardProblem.price);
    expect(
      rateCardProblem([_line(_desk, PriceUnit.day, 100, to: 4), _line(_desk, PriceUnit.day, 90, from: 4)]),
      RateCardProblem.overlap,
    );
    expect(
      rateCardProblem([_line(_desk, PriceUnit.day, 100, to: 4), _line(_desk, PriceUnit.week, 90, from: 2)]),
      isNull,
      reason: 'bands of different units never overlap',
    );
  });
}
