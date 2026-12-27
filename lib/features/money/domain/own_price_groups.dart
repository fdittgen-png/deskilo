// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The prices of a member in the three groups a person asks about: what is owed every month, what is paid only when it is
// used, and what is included. The agreement and the page in Me show these rows, so both say the same.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:intl/intl.dart';

import '../../../core/i18n/money_format.dart';
import 'invoice_line_text.dart' show subscriptionLabel;
import 'own_prices.dart';
import 'report_facts.dart';

/// Whether the prices of a business hold a tax, and which one.
enum PriceTax { vat, salesTax, none }

/// One price of a group: what it is for, what it costs and, for a price paid on use, the unit and what makes it due.
class OwnPriceRow {
  const OwnPriceRow(this.id, this.label, {this.amount = '', this.when = ''});

  /// A stable name of the row, for the screen.
  final String id;
  final String label;
  final String amount;
  final String when;

  /// The row as a design of a report reads it.
  Map<String, Object?> get data => {'label': label, 'amount': amount, 'when': when};
}

/// The three groups with the sentences around them.
class OwnPriceGroups {
  const OwnPriceGroups({
    required this.title,
    required this.from,
    required this.basis,
    required this.discount,
    required this.next,
    required this.monthly,
    required this.onUse,
    required this.included,
  });

  /// "Agreement" once a deal is confirmed, "Price overview" before that.
  final String title;

  /// The day the prices apply from.
  final String from;

  /// Whether tax is in the prices.
  final String basis;

  /// The discount already taken off, or empty.
  final String discount;

  /// The confirmed deal that has not begun, or empty.
  final String next;
  final List<OwnPriceRow> monthly;
  final List<OwnPriceRow> onUse;
  final List<OwnPriceRow> included;

  /// The groups under the names a design of a report uses.
  Map<String, Object?> get data => {
    'document_title': title,
    'terms_from': from,
    'price_basis': basis,
    'terms_discount': discount,
    'next_terms': next,
    'monthly_prices': [for (final row in monthly) row.data],
    'use_prices': [for (final row in onUse) row.data],
    'included_items': [for (final row in included) row.data],
  };
}

/// A place that can be booked as a whole, with what a half-day of it costs this member.
typedef _Place = ({String id, String name, String kind, int cents});

/// The levels, rooms and desks a member can book as a whole, priced by the half-day less the discount of the deal.
List<_Place> _placesOf(ReportStrings strings, AgreementFacts facts) {
  _Place place(String id, String name, String kind, int cents) =>
      (id: id, name: name, kind: kind, cents: facts.prices.supplement(cents));
  return [
    for (final l in facts.levels)
      if (l.bookableAsWhole) place(l.id, l.name, strings.levelReservations, l.priceCents),
    for (final o in facts.offices)
      if (o.bookableAsWhole) place(o.id, o.name, strings.officeReservations, o.priceCents),
    for (final d in facts.desks)
      if (d.bookableAsWhole) place(d.id, d.name, strings.deskReservations, d.priceCents),
  ];
}

/// The groups of the member whose prices [facts] hold, in the words of [strings].
OwnPriceGroups ownPriceGroups(ReportStrings strings, AgreementFacts facts) {
  final prices = facts.prices;
  final day = DateFormat.yMMMd(strings.documentDateLocale);
  final amount = _amounts(strings, facts);
  final places = _placesOf(strings, facts);
  return OwnPriceGroups(
    title: prices.agreed ? strings.ownPricesAgreement : strings.ownPricesOverview,
    from: switch (prices.dealFrom) {
      final from? => strings.ownPricesSince(day.format(from)),
      null => strings.ownPricesAsOf(day.format(facts.now)),
    },
    basis: switch (facts.tax) {
      PriceTax.vat => strings.pricesWithVat,
      PriceTax.salesTax => strings.pricesWithSalesTax,
      PriceTax.none => strings.pricesWithoutVat,
    },
    discount: prices.discountPercent > 0 ? strings.ownPricesDiscount(strings.percentText(prices.discountPercent)) : '',
    next: switch (prices.nextFrom) {
      final from? => strings.ownPricesNext(day.format(from)),
      null => '',
    },
    monthly: [
      if (prices.subscribes)
        OwnPriceRow('fee', subscriptionLabel(strings, prices.sharePct, association: facts.association),
            amount: amount(prices.feeCents)),
    ],
    onUse: [
      if (prices.subscribes || prices.extraHalfDayCents != null)
        OwnPriceRow('extra', strings.agreementExtraHalfDay,
            amount: amount(prices.extraHalfDayCents), when: strings.priceWhenExtra),
      ..._itemRows(strings, facts, amount),
      ..._supplementRows(strings, facts, places, amount),
    ],
    included: _includedRows(strings, prices, places),
  );
}

/// How an amount is said: a price nobody set, one set to nothing, or the sum in the business's currency.
String Function(int? cents) _amounts(ReportStrings strings, AgreementFacts facts) {
  final currency =
      moneyFormat(requireCurrency(facts.workspace?.currencyCode, where: 'letter'), locale: strings.formatLocale);
  return (cents) => switch (cents) {
    null => strings.priceNotSet,
    0 => strings.priceFree,
    _ => currency.formatMinor(cents),
  };
}

/// The services and the packages of days, at the member's price.
List<OwnPriceRow> _itemRows(ReportStrings strings, AgreementFacts facts, String Function(int?) amount) => [
  for (final s in facts.services)
    OwnPriceRow('service-${s.id}', s.name, amount: amount(facts.prices.serviceCents(s)), when: strings.priceWhenService),
  for (final p in facts.packages)
    OwnPriceRow('package-${p.id}', p.name,
        amount: amount(facts.prices.packageCents(p)), when: strings.priceWhenPackage(p.days)),
];

/// The places and the accessories that cost something by the half-day.
List<OwnPriceRow> _supplementRows(
        ReportStrings strings, AgreementFacts facts, List<_Place> places, String Function(int?) amount) =>
    [
      for (final p in places)
        if (p.cents > 0)
          OwnPriceRow('place-${p.id}', strings.supplementOf(p.name, p.kind),
              amount: amount(p.cents), when: strings.priceWhenPlace),
      if (facts.accessoriesCharged)
        for (final a in facts.accessories)
          if (a.supplementCents > 0)
            OwnPriceRow('accessory-${a.id}', a.name,
                amount: amount(facts.prices.supplement(a.supplementCents)), when: strings.priceWhenAccessory),
    ];

/// What the member has without paying more: the half-days of the share, and the places that cost nothing.
List<OwnPriceRow> _includedRows(ReportStrings strings, OwnPrices prices, List<_Place> places) {
  final free = [
    for (final p in places)
      if (p.cents <= 0) p.name,
  ];
  final month = DateFormat.yMMMM(strings.documentDateLocale).format(prices.month);
  return [
    if (prices.includedHalfDays > 0)
      OwnPriceRow('half-days',
          strings.ownPricesHalfDays(prices.includedHalfDays, month, strings.percentText(prices.sharePct.toDouble()))),
    if (free.isNotEmpty) OwnPriceRow('places', strings.ownPricesPlaces(free.join(', '))),
  ];
}
