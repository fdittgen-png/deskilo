// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Renting a place to a customer is one form: who, where, which day, from when until when or how long, and the price with
// its VAT before the tap. Walked from the page that opens it, at the three widths a person has.
import 'dart:io';

import 'package:deskilo/app/space_rental/rentable_places.dart' show rentOutPlacesFromApp;
import 'package:deskilo/app/space_rental/space_rental_screen.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/space_rental_repository.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/space_rental_providers.dart';
import 'package:deskilo/features/plan/domain/grid_geometry.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/plan/domain/office.dart';
import 'package:deskilo/features/reservations/presentation/widgets/space_rent_out.dart';
import 'package:deskilo/features/workspace/domain/site.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/mock_providers.dart';

const _lumi = BillingParty(subjectId: 'c-1', revision: 1, draft: BillingPartyDraft(company: 'Atelier Lumi'));
const _ground = (kind: RentalPlaceKind.level, id: 'l-ground');
const _studio = (kind: RentalPlaceKind.office, id: 'o-studio');

/// Wednesday 13 May 2026, 10:20 in Berlin.
final _now = DateTime.utc(2026, 5, 13, 8, 20);

final _en = AppLocalizationsEn();

/// The price of two hours of the studio, as the form says it.
const _twoHours = '2 × hour · €24.00 = €48.00 incl. VAT 20% (net €40.00)';

/// Rentals that book whole sites too: what was asked is kept, and [refuseSite] is raised once when set, as is [stopSeries]
/// by a booking of several dates.
class _SiteRentals extends FakeRentalSeriesRepository implements SiteRentalRepository {
  _SiteRentals() : super(space: (taken: null, vatPercent: () => 20));

  final sites = <SiteRental>[];
  PostgrestException? refuseSite;
  PostgrestException? stopSeries;

  @override
  Future<RentalSeriesBooked> rentSeries(
    RentalSeriesAsk ask, {
    required String requestId,
    required String customerId,
  }) async {
    final stopped = stopSeries;
    stopSeries = null;
    if (stopped != null) throw stopped;
    return super.rentSeries(ask, requestId: requestId, customerId: customerId);
  }

  @override
  Future<List<String>> rentSite(SiteRental ask) async {
    final refusal = refuseSite;
    refuseSite = null;
    if (refusal != null) throw refusal;
    sites.add(ask);
    return [for (final floor in ask.prices.keys) 'r-$floor'];
  }
}

/// The rate of the business's standard VAT; its read fails while [broken].
class _Rates extends DemoTaxReporting {
  _Rates(super._m);

  bool broken = false;

  @override
  Future<List<VatRate>> fetchVatRates(String workspaceId) =>
      broken ? Future.error(StateError('no answer')) : super.fetchVatRates(workspaceId);
}

/// The business's figures, with those rates.
class _Money extends DemoMoney {
  late final rates = _Rates(this);

  @override
  _Rates get taxReporting => rates;
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

/// Picks [hour]:[minute] in the time field [field].
Future<void> _pickTime(WidgetTester tester, String field, int hour, int minute) async {
  await tester.ensureVisible(_key(field));
  await tester.tap(_key(field));
  await _frames(tester);
  await tester.tap(find.byIcon(Icons.keyboard_outlined));
  await _frames(tester);
  final fields = find.descendant(of: find.byType(TimePickerDialog), matching: find.byType(TextField));
  await tester.enterText(fields.first, '$hour');
  await tester.enterText(fields.last, '$minute'.padLeft(2, '0'));
  await tester.tap(find.text('OK'));
  await _frames(tester);
}

/// What a test holds of the page it opened.
typedef _Page = ({_SiteRentals rentals, _Rates rates, FakeBillingCustomerRepository customers});

/// The page of renting out, [width] wide, of a business in Berlin that charges 20% VAT (none with [vat] false) and rents its
/// studio at €24 an hour.
Future<_Page> _pump(WidgetTester tester, {
  bool floorPriced = false,double width = 1440, double height = 900, double textScale = 1, bool vat = true}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  WorkspaceTime.install('Europe/Berlin');
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearAllTestValues();
    WorkspaceTime.reset();
  });
  final rentals = _SiteRentals();
  await rentals.setLines('ws-1', _studio, [
    const PriceRuleLine(place: _studio, unit: PriceUnit.hour, priceMinor: 2400),
    const PriceRuleLine(place: _studio, unit: PriceUnit.month, priceMinor: 90000),
  ]);
  if (floorPriced) {
    await rentals.setLines('ws-1', _ground, [
      const PriceRuleLine(place: _ground, unit: PriceUnit.hour, priceMinor: 6000),
    ]);
  }
  final plan = FakeFloorPlanRepository();
  plan.levels.add(const Level(id: 'l-ground', workspaceId: 'ws-1', name: 'Ground floor', sortOrder: 0));
  for (final (id, name) in [('o-studio', 'Studio'), ('o-archive', 'Archive')]) {
    plan.offices.add(
      Office(
        id: id,
        workspaceId: 'ws-1',
        levelId: 'l-ground',
        name: name,
        color: 0,
        bookableAsWhole: true,
        rect: const GridRect(x: 0, y: 0, w: 4, h: 4),
      ),
    );
  }
  final spaces = FakeWorkspaceRepository.withWorkspace();
  spaces.workspaces[0] = spaces.workspaces[0].copyWith(vatRegime: vat ? 'vat_registered' : 'franchise');
  spaces.sites.add(const Site(id: 's-1', workspaceId: 'ws-1', name: 'Harbour', isDefault: true));
  final money = _Money()..vatRates = const [VatRate(id: 'v-1', label: 'Standard', percent: 20, isDefault: true)];
  final customers = FakeBillingCustomerRepository()..seed('ws-1', _lumi);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: spaces, floorPlan: plan, money: money, clock: FixedClock(_now)),
        rentOutPlacesFromApp,
        spaceRentalRepositoryProvider.overrideWithValue(rentals),
        billingCustomerRepositoryProvider.overrideWithValue(customers),
        enabledFeaturesSyncProvider.overrideWithValue(const {
          WorkspaceFeature.moneyTab,
          WorkspaceFeature.placeBooking,
          WorkspaceFeature.spaceRental,
          WorkspaceFeature.billingCustomers,
        }),
        myPermissionsProvider.overrideWithValue(const {
          WorkspacePermission.manageBilling,
          WorkspacePermission.manageBillingCustomers,
        }),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: SpaceRentalScreen(),
      ),
    ),
  );
  await _frames(tester);
  return (rentals: rentals, rates: money.rates, customers: customers);
}

/// Taps [key], scrolled into view first.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pump();
  await tester.tap(_key(key));
  await _frames(tester);
}

/// Opens the form and chooses Atelier Lumi.
Future<void> _start(WidgetTester tester) async {
  await _tap(tester, 'business-rental-start');
  await _tap(tester, 'space-rent-out-customer');
  await tester.tap(find.text('Atelier Lumi').last);
  await _frames(tester);
}

/// Chooses [entry] in the list of the place field.
Future<void> _choose(WidgetTester tester, String entry) async {
  await _tap(tester, 'space-rent-out-place');
  await _tap(tester, entry);
}

/// Types [day] (month first, as the app's English writes it).
Future<void> _day(WidgetTester tester, String day) async {
  await tester.ensureVisible(_key('space-rent-out-day'));
  await tester.enterText(_key('space-rent-out-day'), day);
  await _frames(tester);
}

/// The studio next Wednesday from 9 to 11, for Atelier Lumi.
Future<void> _fill(WidgetTester tester) async {
  await _start(tester);
  await _choose(tester, 'rent-out-place-o-studio');
  await _day(tester, '05/20/2026');
  await _pickTime(tester, 'space-rent-out-from', 9, 0);
  await _pickTime(tester, 'space-rent-out-until', 11, 0);
}

/// That the price stands above the button, both inside [bottom], and nothing overflowed.
void _priceAboveButton(WidgetTester tester, double bottom) {
  final price = tester.getRect(_key('space-rent-out-quote'));
  final button = tester.getRect(_key('space-rent-out-confirm'));
  expect(price.bottom, lessThanOrEqualTo(button.top));
  expect(button.bottom, lessThanOrEqualTo(bottom));
  expect(price.top, greaterThanOrEqualTo(0));
  expect(tester.takeException(), isNull);
}

/// Repeats the rental every week until [day] (month first).
Future<void> _weeklyUntil(WidgetTester tester, String day) async {
  await _tap(tester, 'space-rent-out-repeat');
  await tester.tap(find.text(_en.repeatWeekly).last);
  await _frames(tester);
  await tester.ensureVisible(_key('space-rent-out-repeat-until'));
  await tester.enterText(_key('space-rent-out-repeat-until'), day);
  await _frames(tester);
}

/// The studio on the Wednesday [day] of 2026 (month, day) from 9 to 11, already rented to someone else.
Future<void> _taken(_Page page, int month, int day) => page.rentals.rent('ws-1', (
  requestId: 'other-$month-$day',
  customerId: 'c-2',
  place: _studio,
  startsAt: DateTime.utc(2026, month, day, 7),
  endsAt: DateTime.utc(2026, month, day, 9),
  unit: null,
  units: null,
));

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('a room is rented every Wednesday, the taken dates listed before, at ${width.round()} px', (tester) async {
      final page = await _pump(tester, width: width, textScale: width == 390 ? 2 : 1);
      await _taken(page, 6, 3);
      await _fill(tester);
      await _weeklyUntil(tester, '06/17/2026');
      expect(find.text('1 of 5 dates is taken: Jun 3, 2026'), findsOneWidget);
      expect(find.text('4 dates = €192.00 incl. VAT 20% (net €160.00)'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _tap(tester, 'space-rent-out-confirm');
      final mine = page.rentals.rentals.where((r) => r.customerId == 'c-1');
      expect(mine.map((r) => r.startsAt.day), [20, 27, 10, 17]);
      expect(find.textContaining('Not booked, the place is taken: Jun 3, 2026'), findsOneWidget);
    });
  }

  testWidgets('a date taken between the list and the tap is named in the notice', (tester) async {
    final page = await _pump(tester);
    await _fill(tester);
    await _weeklyUntil(tester, '06/03/2026');
    expect(_key('space-rent-out-taken'), findsNothing);
    await _taken(page, 5, 27);
    await _tap(tester, 'space-rent-out-confirm');
    expect(find.textContaining('Not booked, the place is taken: May 27, 2026'), findsOneWidget);
  });

  testWidgets('a server too slow to book several dates says that nothing was saved; the next tap books them', (tester) async {
    final page = await _pump(tester);
    await _fill(tester);
    await _weeklyUntil(tester, '06/03/2026');
    page.rentals.stopSeries = const PostgrestException(message: 'statement timeout', code: PgCode.queryCanceled);
    await _tap(tester, 'space-rent-out-confirm');
    expect(find.text('The server was too slow and stopped. Nothing was saved. Try again.'), findsOneWidget);
    expect(page.rentals.rentals, isEmpty);
    await _tap(tester, 'space-rent-out-confirm');
    expect(page.rentals.rentals, hasLength(3));
  });

  testWidgets('a repeat needs a last day, not before the first and within sixty dates', (tester) async {
    final page = await _pump(tester);
    await _fill(tester);
    await _tap(tester, 'space-rent-out-repeat');
    await tester.tap(find.text(_en.repeatWeekly).last);
    await _frames(tester);
    expect(find.text(_en.spaceRentalDatesWait), findsOneWidget);
    await tester.enterText(_key('space-rent-out-repeat-until'), '07/14/2027');
    await _tap(tester, 'space-rent-out-confirm');
    expect(find.text(_en.spaceRentalRepeatTooMany(60)), findsWidgets);
    expect(page.rentals.rentals, isEmpty);
  });

  testWidgets('a whole site is booked once: it has no Repeats', (tester) async {
    await _pump(tester, floorPriced: true);
    await _start(tester);
    expect(_key('space-rent-out-repeat'), findsOneWidget);
    await _choose(tester, 'rent-out-site-s-1');
    expect(_key('space-rent-out-repeat'), findsNothing);
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets(width == 1440 ? 'a room is rented for next Wednesday' : 'a room is rented at ${width.round()} px', (tester) async {
      final page = await _pump(tester, width: width);
      await _fill(tester);
      expect(find.text(_twoHours), findsOneWidget);
      expect(find.text('Wed, May 20 · 09:00 – 11:00'), findsOneWidget);
      _priceAboveButton(tester, 900);
      final day = tester.getRect(_key('space-rent-out-day'));
      final from = tester.getRect(_key('space-rent-out-from'));
      if (width == 390) {
        expect(from.top, greaterThanOrEqualTo(day.bottom), reason: 'one column on a phone');
      } else {
        expect(from.left, greaterThanOrEqualTo(day.right), reason: 'the times beside the day');
      }
      if (width == 1440) {
        expect(tester.getRect(_key('space-rent-out-confirm')).left, greaterThan(width / 2), reason: 'a task beside the page');
        expect(
          tester.getRect(_key('business-rental-start')).right,
          lessThan(tester.getRect(find.byType(RentOutTask)).left),
          reason: 'the page is still seen beside it',
        );
      }
      await _tap(tester, 'space-rent-out-confirm');
      final rented = page.rentals.rentals.single;
      expect((rented.customerId, rented.place, rented.amountCents), ('c-1', _studio, 4800));
      expect((rented.startsAt, rented.endsAt), (DateTime.utc(2026, 5, 20, 7), DateTime.utc(2026, 5, 20, 9)));
      expect(_key('space-rent-out-confirm'), findsNothing, reason: 'the form is closed');
    });
  }

  testWidgets('large text and an open keyboard on a phone keep the price above the button', (tester) async {
    await _pump(tester, width: 390, height: 844, textScale: 2);
    await _fill(tester);
    _priceAboveButton(tester, 844);
    const keyboard = 336.0;
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
    await _frames(tester);
    _priceAboveButton(tester, 844 - keyboard);
  });

  testWidgets('a place without a price is shown when asked for, and says so with the way to set it', (tester) async {
    await _pump(tester);
    await _start(tester);
    await _tap(tester, 'space-rent-out-place');
    expect(_key('rent-out-place-o-studio'), findsOneWidget);
    expect(_key('rent-out-place-o-archive'), findsNothing);
    expect(_key('rent-out-site-s-1'), findsNothing, reason: 'its floor has no price');
    await _tap(tester, 'rent-out-show-unpriced');
    expect(find.text('${_en.spaceRentalWholeFloor} · ${_en.spaceRentalWithoutPrice}'), findsOneWidget);
    expect(find.text(_en.spaceRentalWithoutPrice), findsOneWidget);
    await _tap(tester, 'rent-out-place-o-archive');
    expect(find.text(_en.spaceRentalNoFee), findsOneWidget);
    expect(_key('space-rent-out-quote'), findsNothing);
  });

  testWidgets('the search narrows the places by name and says when none is left', (tester) async {
    await _pump(tester);
    await _start(tester);
    await _tap(tester, 'space-rent-out-place');
    await tester.enterText(_key('rent-out-place-search'), 'ground stu');
    await _frames(tester);
    expect(_key('rent-out-place-o-studio'), findsOneWidget);
    await tester.enterText(_key('rent-out-place-search'), 'cellar');
    await _frames(tester);
    expect(_key('rent-out-place-o-studio'), findsNothing);
    expect(find.text(_en.placeNoMatch), findsOneWidget);
  });

  testWidgets('a whole site is an entry of the same field, rented at the prices shown', (tester) async {
    final page = await _pump(tester, floorPriced: true);
    await _start(tester);
    await _choose(tester, 'rent-out-site-s-1');
    await _day(tester, '05/20/2026');
    await _pickTime(tester, 'space-rent-out-from', 9, 0);
    await _pickTime(tester, 'space-rent-out-until', 11, 0);
    expect(find.text('${_en.spaceRentalWholeSite} = €120.00 incl. VAT 20% (net €100.00)'), findsOneWidget);
    expect(find.text(_en.labelWithValue('Ground floor', '€120.00')), findsOneWidget);

    // the price changed on the server since it was read: said as that, and the form keeps what was chosen
    page.rentals.refuseSite = const PostgrestException(message: 'price changed', code: DkCode.dkk38);
    await _tap(tester, 'space-rent-out-confirm');
    expect(find.text(_en.spaceRentalPriceChanged), findsOneWidget);
    expect(page.rentals.sites, isEmpty);

    await _tap(tester, 'space-rent-out-confirm');
    final asked = page.rentals.sites.single;
    expect((asked.customerId, asked.siteId), ('c-1', 's-1'));
    expect(asked.prices, {'l-ground': 12000});
    expect((asked.from, asked.to), (DateTime.utc(2026, 5, 20, 7), DateTime.utc(2026, 5, 20, 9)));
  });

  testWidgets('a new customer is added from the form and chosen', (tester) async {
    final page = await _pump(tester);
    await _tap(tester, 'business-rental-start');
    await _tap(tester, 'space-rent-out-customer');
    await _tap(tester, 'customer-pick-new');
    await tester.enterText(
      find.descendant(of: _key('billing-customer-company'), matching: find.byType(EditableText)),
      'Nordlicht GmbH',
    );
    await _tap(tester, 'billing-customer-save');
    expect(page.customers.calls, contains('create'));
    expect(_key('billing-customer-save'), findsNothing);
    expect(find.descendant(of: _key('space-rent-out-customer'), matching: find.text('Nordlicht GmbH')), findsOneWidget);
    await _choose(tester, 'rent-out-place-o-studio');
    await _tap(tester, 'space-rent-out-confirm');
    final added = page.customers.of('ws-1').singleWhere((c) => c.displayName == 'Nordlicht GmbH');
    expect(page.rentals.rentals.single.customerId, added.subjectId);
  });

  testWidgets('what is missing is said under its field, and nothing is sent', (tester) async {
    final page = await _pump(tester);
    await _tap(tester, 'business-rental-start');
    expect(find.text(_en.spaceRentalPriceWaits), findsOneWidget);
    await _tap(tester, 'space-rent-out-confirm');
    expect(find.text(_en.quoteChooseCustomer), findsOneWidget);
    expect(find.text(_en.spaceRentalChoosePlace), findsOneWidget);
    expect(page.rentals.rentals, isEmpty);
  });

  testWidgets('a day before today and an end before the start are refused under their fields', (tester) async {
    final page = await _pump(tester);
    await _fill(tester);
    await _pickTime(tester, 'space-rent-out-until', 8, 0);
    expect(_key('space-rent-out-quote'), findsNothing);
    await _tap(tester, 'space-rent-out-confirm');
    expect(find.text(_en.spaceRentalEndNotAfterStart), findsOneWidget);
    await _pickTime(tester, 'space-rent-out-until', 11, 0);
    expect(find.text(_en.spaceRentalEndNotAfterStart), findsNothing);
    await _day(tester, '05/12/2026');
    await _tap(tester, 'space-rent-out-confirm');
    expect(find.text(_en.spaceRentalPastDay), findsOneWidget);
    expect(page.rentals.rentals, isEmpty);
    expect(_key('space-rent-out-quote'), findsNothing);
    await _day(tester, '05/13/2026');
    expect(find.text(_twoHours), findsOneWidget, reason: 'today itself can be rented');
  });

  testWidgets('a length of a month shows both dates and is charged by the month', (tester) async {
    final page = await _pump(tester);
    await _fill(tester);
    await _tap(tester, 'space-rent-out-unit');
    await tester.tap(find.text(_en.spaceRentalUnitMonth).last);
    await _frames(tester);
    expect(_key('space-rent-out-until'), findsNothing);
    expect(find.text('1 × month · €900.00 = €900.00 incl. VAT 20% (net €750.00)'), findsOneWidget);
    final period = tester.widget<Text>(_key('space-rent-out-period')).data!;
    expect(period, allOf(contains('May 20'), contains('Jun 20')));
    await _tap(tester, 'space-rent-out-confirm');
    expect(page.rentals.rentals.single.endsAt, DateTime.utc(2026, 6, 20, 7));
  });

  testWidgets('a business that charges no VAT shows the amount alone', (tester) async {
    await _pump(tester, vat: false);
    await _fill(tester);
    expect(find.text('2 × hour · €24.00 = €48.00'), findsOneWidget);
  });

  testWidgets('a VAT rate that cannot be read is no price without VAT; Try again reads it', (tester) async {
    final page = await _pump(tester);
    page.rates.broken = true;
    await _fill(tester);
    expect(_key('space-rent-out-quote'), findsNothing);
    page.rates.broken = false;
    await _tap(tester, 'space-rent-out-quote-retry');
    expect(find.text(_twoHours), findsOneWidget);
  });

  test('no page of renting out opens the booking sheet of a member', () {
    final opened = [
      for (final f in Directory('lib/app/space_rental').listSync(recursive: true).whereType<File>())
        if (f.readAsStringSync().contains('BookingSheet')) f.path,
    ];
    expect(opened, isEmpty);
    expect(File('lib/features/reservations/presentation/widgets/space_rent_out.dart').readAsStringSync(), isNot(contains('BookingSheet')));
  });
}
