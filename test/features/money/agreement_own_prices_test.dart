// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The agreement of a member names the member's own prices, in three groups: what is owed every month, what is paid only
// when used, and what is included.
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/fee_band.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/own_price_groups.dart';
import 'package:deskilo/features/money/domain/own_prices.dart';
import 'package:deskilo/features/money/domain/package.dart';
import 'package:deskilo/features/money/domain/price_negotiation.dart';
import 'package:deskilo/features/money/domain/report_data_letters.dart';
import 'package:deskilo/features/money/domain/report_facts.dart';
import 'package:deskilo/features/money/domain/report_letter_layouts.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/plan/domain/accessory.dart';
import 'package:deskilo/features/plan/domain/desk.dart';
import 'package:deskilo/features/plan/domain/grid_geometry.dart';
import 'package:deskilo/features/plan/domain/office.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

const _workspace = Workspace(id: 'ws-1', name: 'Space', countryCode: 'FR', currencyCode: 'EUR', inviteCode: 'x', timezone: 'Europe/Paris');
final _month = DateTime(2026, 7);
const _band = FeeBand(id: 'b1', workspaceId: 'ws-1', fromPct: 0, toPct: 100, feeCents: 25000, overageFeeCents: 1500);
const _rect = GridRect(x: 0, y: 0, w: 1, h: 1);
const _room = Office(id: 'o1', workspaceId: 'ws-1', levelId: 'l1', name: 'Quiet room', color: 0, bookableAsWhole: true, rect: _rect);
const _desk = Desk(id: 'd1', workspaceId: 'ws-1', officeId: 'o1', name: 'Window desk', bookableAsWhole: true, priceCents: 3000, rect: _rect);

/// The statement of an ordinary month of July 2026, as the server answers it for a member at [pct] percent.
Statement _statement({int pct = 50, int fee = 25000, int rate = 1500}) => Statement(
      period: '2026-07',
      subscriptionPct: pct,
      feeCents: fee,
      includedHalfDays: (22 * 2 * pct / 100).ceil(),
      openDays: 22,
      usedHalfDays: 0,
      extraHalfDays: 0,
      overageCents: 0,
      creditsCents: 0,
      balanceCents: -fee,
      overageRateCents: rate,
    );

/// The deals of a member, with [active] as the server's reader names it.
PriceNegotiation _deals(NegotiationDeal? active, {NegotiationDeal? next}) =>
    PriceNegotiation(defaultFeeCents: 25000, defaultOverageFeeCents: 1500, active: active, next: next);

NegotiationDeal _deal({int? fee, int? extra, double? discount, DateTime? from, Map<String, Map<String, int>> items = const {}}) =>
    NegotiationDeal(
      feeCents: fee,
      overageFeeCents: extra,
      discountPercent: discount,
      items: items,
      validFrom: from ?? DateTime(2026, 5),
      status: 'active',
    );

/// The data of the document for [prices], in a space with one included room and one desk at 30 euros.
Map<String, Object?> _document(OwnPrices prices,
        {List<ServiceItem> services = const [],
        List<Package> packages = const [],
        List<Accessory> accessories = const [],
        bool accessoriesCharged = true,
        PriceTax tax = PriceTax.vat}) =>
    agreementReportData(
      const ReportStrings(),
      AgreementFacts(
        now: DateTime(2026, 7, 15),
        workspace: _workspace,
        prices: prices,
        bands: const [_band],
        services: services,
        packages: packages,
        offices: const [_room],
        desks: const [_desk],
        accessories: accessories,
        accessoriesCharged: accessoriesCharged,
        tax: tax,
      ),
      memberName: 'Ana',
      subscriptionPct: prices.sharePct,
      reference: ActiveTaxReference.current,
    );

/// The rows of the group [key], each as "label | amount | when".
List<String> _rows(Map<String, Object?> data, String key) => [
      for (final row in (data[key]! as List).cast<Map<String, Object?>>())
        [row['label'], row['amount'], row['when']].where((v) => v != null && v != '').join(' | '),
    ];

void main() {
  test(
      '€100 a month, €12 for an extra half day, €30 for a desk, an included room: €100 is owed each month, the others '
      'stand under what they are for', () {
    final data = _document(ownPricesOf(
        month: _month, statement: _statement(fee: 10000, rate: 1200), bands: const [_band], deals: _deals(_deal(fee: 10000, extra: 1200))));

    expect(_rows(data, 'monthly_prices'), ['Subscription 50% | €100.00']);
    expect(_rows(data, 'use_prices'), [
      'Extra half-day | €12.00 | per half-day beyond the included ones',
      'Window desk — Desk reservations | €30.00 | per half-day, booked as a whole',
    ]);
    expect(_rows(data, 'included_items'), [
      '22 half-days in July 2026 (50% of the open days)',
      'Booking as a whole: Quiet room',
    ]);
    expect(data['document_title'], 'Agreement');
    expect(data['terms_from'], 'These prices apply since May 1, 2026.');
    expect([..._rows(data, 'monthly_prices'), ..._rows(data, 'use_prices')].join(), isNot(contains('250.00')), reason: 'nothing about the catalogue');
  });

  group('the figures equal the statement of an ordinary month', () {
    for (final (name, deal) in [
      ('a deal', _deal(fee: 10000, extra: 1200)),
      ('a deal on the fee alone', _deal(fee: 10000)),
      ('a discount', _deal(discount: 10)),
      ('the plain catalogue', null),
    ]) {
      test(name, () {
        final statement = _statement(fee: deal?.feeCents ?? 25000, rate: deal?.overageFeeCents ?? 1500);
        final prices = ownPricesOf(month: _month, statement: statement, bands: const [_band], deals: _deals(deal));
        expect(prices.feeCents, statement.feeCents);
        expect(prices.extraHalfDayCents, statement.overageRateCents);
        expect(prices.sharePct, statement.subscriptionPct);
        expect(prices.includedHalfDays, statement.includedHalfDays);
        // one half-day of the desk, as member_statement takes the discount from it
        expect(prices.supplement(3000), deal?.discountPercent == null ? 3000 : 2700);
      });
    }
  });

  test('a price nobody set, a free one and an included one are told apart', () {
    final unset = _document(ownPricesOf(month: _month, statement: _statement(fee: 0, rate: 0), bands: const []));
    expect(_rows(unset, 'monthly_prices'), ['Subscription 50% | Not set']);
    expect(_rows(unset, 'use_prices').first, 'Extra half-day | Not set | per half-day beyond the included ones');

    final free = _document(
        ownPricesOf(
            month: _month,
            statement: _statement(fee: 0, rate: 0),
            bands: [_band.copyWith(feeCents: 0, overageFeeCents: 0)]),
        services: const [ServiceItem(id: 's1', workspaceId: 'ws-1', name: 'Water', priceCents: 0, active: true)]);
    expect(_rows(free, 'monthly_prices'), ['Subscription 50% | Free of charge']);
    expect(_rows(free, 'use_prices'), contains('Water | Free of charge | each time you take it'));
    expect(_rows(free, 'included_items'), contains('Booking as a whole: Quiet room'));
  });

  test('a member without a deal gets a price overview of the catalogue', () {
    final data = _document(ownPricesOf(month: _month, statement: _statement(), bands: const [_band], deals: _deals(null)),
        services: const [ServiceItem(id: 's1', workspaceId: 'ws-1', name: 'Coffee', priceCents: 150, active: true)],
        packages: const [Package(id: 'p1', workspaceId: 'ws-1', name: 'Ten days', days: 10, priceCents: 9000)]);
    expect(data['document_title'], 'Price overview');
    expect(data['terms_from'], 'Prices as of Jul 15, 2026.');
    expect(_rows(data, 'monthly_prices'), ['Subscription 50% | €250.00']);
    expect(_rows(data, 'use_prices'), contains('Coffee | €1.50 | each time you take it'));
    expect(_rows(data, 'use_prices'), contains('Ten days | €90.00 | for 10 days, when you buy it'));
    expect(data['next_terms'], '');
  });

  test('the prices agreed for a service and a package stand in place of the catalogue', () {
    final data = _document(
        ownPricesOf(
            month: _month,
            statement: _statement(),
            bands: const [_band],
            deals: _deals(_deal(items: {
              'services': {'s1': 100},
              'packages': {'p1': 8000},
            }))),
        services: const [ServiceItem(id: 's1', workspaceId: 'ws-1', name: 'Coffee', priceCents: 150, active: true)],
        packages: const [Package(id: 'p1', workspaceId: 'ws-1', name: 'Ten days', days: 10, priceCents: 9000)]);
    expect(_rows(data, 'use_prices'), contains('Coffee | €1.00 | each time you take it'));
    expect(_rows(data, 'use_prices'), contains('Ten days | €80.00 | for 10 days, when you buy it'));
  });

  test('a deal that has not begun is named with its day, below the terms of today', () {
    final prices = ownPricesOf(
        month: _month, statement: _statement(), bands: const [_band], deals: _deals(_deal(fee: 10000, from: DateTime(2026, 9))));
    final data = _document(prices);
    expect(_rows(data, 'monthly_prices'), ['Subscription 50% | €250.00'], reason: 'the deal does not hold yet');
    expect(data['next_terms'], 'A new deal is confirmed and applies from Sep 1, 2026.');
    expect(data['document_title'], 'Agreement', reason: 'something is agreed');
  });

  test('a deal that begins within a month holds from the next first day', () {
    final prices = ownPricesOf(
        month: DateTime(2026, 7), statement: _statement(fee: 10000), bands: const [_band],
        deals: _deals(_deal(fee: 10000, from: DateTime(2026, 5, 15))));
    expect(prices.dealFrom, DateTime(2026, 6));
  });

  test('a discount is taken from the places and accessories, and accessories that are not charged are left out', () {
    const lamp = Accessory(id: 'a1', workspaceId: 'ws-1', name: 'Screen', supplementCents: 200, active: true, sortOrder: 0);
    final prices =
        ownPricesOf(month: _month, statement: _statement(), bands: const [_band], deals: _deals(_deal(discount: 10)));
    final data = _document(prices, accessories: const [lamp]);
    expect(_rows(data, 'use_prices'), contains('Window desk — Desk reservations | €27.00 | per half-day, booked as a whole'));
    expect(_rows(data, 'use_prices'), contains('Screen | €1.80 | per half-day at a place that has it'));
    expect(data['terms_discount'], 'A discount of 10% on places and accessories is already taken off.');
    final off = _document(prices, accessories: const [lamp], accessoriesCharged: false);
    expect(_rows(off, 'use_prices').join(), isNot(contains('Screen')));
  });

  test('the document says whether tax is in the prices', () {
    final prices = ownPricesOf(month: _month, statement: _statement(), bands: const [_band]);
    expect(_document(prices)['price_basis'], 'Prices include VAT.');
    expect(_document(prices, tax: PriceTax.salesTax)['price_basis'], 'Prices include sales tax.');
    expect(_document(prices, tax: PriceTax.none)['price_basis'], 'No VAT is charged.');
  });

  test('a design with the old placeholders prints what it printed before', () {
    final data = _document(ownPricesOf(
        month: _month, statement: _statement(fee: 10000), bands: const [_band], deals: _deals(_deal(fee: 10000))));
    expect((data['lines']! as List).cast<Map<String, Object?>>().map((l) => '${l['label']} ${l['amount']}'),
        ['Subscription 50% €250.00', 'Extra half-day €15.00', 'Window desk — Desk reservations €30.00']);
    expect(data['total'], '€250.00');
    expect(data['has_vat'], isFalse);
  });

  test('a member without a subscription owes nothing each month', () {
    final data = _document(ownPricesOf(month: _month, statement: _statement(pct: 0, fee: 0, rate: 0), bands: const [_band]));
    expect(_rows(data, 'monthly_prices'), isEmpty);
    expect(_rows(data, 'included_items'), ['Booking as a whole: Quiet room']);
  });

  test('every shipped design of the document prints the three groups and none of the old rows', () {
    for (final bands in [
      defaultBandsForDoc('agreement', AppLocalizationsEn()),
      for (final preset in presetsForDoc('agreement', AppLocalizationsEn())) preset.bands,
    ]) {
      for (final list in ['monthly_prices', 'use_prices', 'included_items']) {
        expect(bands.body, contains('in $list %}'));
      }
      expect(bands.body, isNot(contains('in lines %}')));
      expect(renderReportBands(bands: bands, data: _document(ownPricesOf(
          month: _month, statement: _statement(), bands: const [_band])))!.body, isNotEmpty);
    }
    final letter = defaultLetterLayoutXml('agreement', const LetterStrings());
    expect(letter, allOf(contains('Every month'), contains('Only when used'), contains('Included')));
  });
}
