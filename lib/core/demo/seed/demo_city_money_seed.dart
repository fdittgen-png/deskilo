// SPDX-License-Identifier: AGPL-3.0-or-later
// Synthetic monthly invoices and matched payments for city demos.
import 'package:deskilo_document_model/paper.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/country/country_catalog.dart';
import '../../../features/money/domain/invoice_pdf_template.dart';
import '../../../features/reservations/domain/reservation.dart';
import '../../../features/workspace/domain/member.dart';
import '../../time/calendar_days.dart';
import '../data/demo_money.dart';
import '../data/workspace_repository.dart';
import 'demo_offer_domain.dart';

typedef CityMoneySpec = ({
  String workspaceId,
  String prefix,
  String name,
  String currency,
  DateTime now,
  int years,
  List<Reservation> hourlyBookings,
  double vatPercent,
  List<({String siteId, String memberId, DateTime month})> siteRentals,
});

/// #3863 — what a business invoices every month: the invoice's title, the
/// monthly fee's line, the address its members are billed at, its catalogue
/// of services (name, unit price in minor units, kept in stock), and whether
/// its owner is billed too (a coworking owner is a member of the space; a
/// practice's owner is not her own client).
typedef CityMoneyWords = ({
  String title,
  String fee,
  String memberAddress,
  List<(String, int, bool)> catalogue,
  bool billsOwner,
});

/// The invented address a member of the city's business is billed at: the
/// street and the town of the space, told by its currency.
String _memberAddress(String currency) => switch (currency) {
  'GBP' => 'Example Street, London',
  'CHF' => 'Beispielstrasse, Zurich',
  'EUR' => 'Via Esempio, Milano',
  _ => 'Example Avenue, New York',
};

/// [words]: a coworking space's when not given (#3863: a practice names its
/// own services). [newcomer] is a member of last month, for whom no invoice of
/// the years before is made.
void seedCityMoney(
  DemoMoney money,
  FakeWorkspaceRepository workspace,
  CityMoneySpec spec, {
  CityMoneyWords? words,
  int priceLevelPercent = 100,
  String? newcomer,
}) => _CityMoney(money, workspace, spec, words, priceLevelPercent, newcomer)..seed().._series();

class _CityMoney {
  _CityMoney(
    this.money,
    this.workspace,
    this.spec,
    this.words,
    this.priceLevelPercent,
    this.newcomer,
  );
  final DemoMoney money;
  final FakeWorkspaceRepository workspace;
  final CityMoneySpec spec;
  final CityMoneyWords? words;

  /// The member of last month, left out of the invoices made here.
  final String? newcomer;

  /// #4130 -- the town's price level against the catalogue's base prices.
  final int priceLevelPercent;

  /// [base] minor units at the town's price level, rounded to the minor unit.
  int _atLevel(int base) => (base * priceLevelPercent + 50) ~/ 100;

  List<(String, int, bool)> get catalogue => [
    for (final (name, price, kept) in words?.catalogue ?? _coworking)
      (name, _atLevel(price), kept),
  ];
  static const _coworking = <(String, int, bool)>[
    ('Coffee', 250, true),
    ('Tea', 200, true),
    ('Bottled water', 150, true),
    ('Sweets and snacks', 200, true),
    ('Beer', 400, true),
    ('Black and white pages', 15, false),
    ('Colour pages', 50, false),
    ('Copies', 20, false),
    ('3D print jobs', 500, false),
  ];

  void seed() {
    final workspaceId = spec.workspaceId, prefix = spec.prefix;
    final now = spec.now;
    final years = spec.years;
    final hourlyBookings = spec.hourlyBookings;
    money.services
      ..clear()
      ..addAll([
        for (final (index, item) in catalogue.indexed)
          ServiceItem(
            id: '$prefix-service-$index',
            workspaceId: workspaceId,
            name: item.$1,
            priceCents: item.$2,
            active: true,
            stock: item.$3 ? 50 : null,
          ),
      ]);
    final members = [
      if (words?.billsOwner ?? true) workspace.myMember,
      // a client who came last month has no years of invoices behind them
      for (final m in workspace.otherMembers)
        if (m.id != newcomer) m,
    ];
    final hours = <(String, String), int>{};
    for (final booking in hourlyBookings) {
      final period = yearMonth(booking.startsAt.year, booking.startsAt.month);
      final key = (booking.memberId, period);
      final minutes = booking.endsAt.difference(booking.startsAt).inMinutes;
      hours[key] = (hours[key] ?? 0) + (minutes + 59) ~/ 60;
    }
    final stop = DateTime(now.year, now.month);
    var month = DateTime(now.year - years, now.month);
    while (month.isBefore(stop)) {
      for (final (index, member) in members.indexed) {
        _member(month, index, member, hours);
      }
      month = DateTime(month.year, month.month + 1);
    }
    _template();
  }

  String _paperOf(String workspaceId) {
    final country = workspace.workspaces
        .firstWhere((w) => w.id == workspaceId)
        .countryCode;
    // #5115 -- a demo country the catalogue does not list keeps the default
    final paper = CountryCatalog.lookup(country)?.paper;
    return paper == null || paper == Paper.a4 ? '' : paper.wire;
  }

  void _member(
    DateTime month,
    int index,
    Member member,
    Map<(String, String), int> hours,
  ) {
    final workspaceId = spec.workspaceId, prefix = spec.prefix;
    final name = spec.name, currency = spec.currency;
    final vatPercent = spec.vatPercent;
    final siteRentals = spec.siteRentals;
    final period = yearMonth(month.year, month.month);
    final id = '$prefix-invoice-$period-$index';
    final charge = _atLevel(member.subscriptionPct < 100 ? 18000 : 36000);
    final quantities = [
      (index + month.month) % 5,
      (index + month.month) % 3,
      (index * 2 + month.month) % 6,
      (index + month.month) % 4,
      (index + month.month) % 3,
      (index * 3 + month.month) % 25,
      (index + month.month) % 8,
      (index + month.month) % 6,
      (index + month.month) % 2,
    ];
    final sales = [
      for (final (i, item) in catalogue.indexed)
        (item.$1, quantities[i % quantities.length], item.$2),
    ];
    final supplies = sales.fold<int>(0, (sum, item) => sum + item.$2 * item.$3);
    final bookedHours = hours[(member.id, period)] ?? 0;
    final usage = bookedHours * 800;
    final rentals = siteRentals
        .where(
          (r) =>
              r.memberId == member.id &&
              r.month.year == month.year &&
              r.month.month == month.month,
        )
        .toList();
    final amount = charge + supplies + usage + rentals.length * 500000;
    // Snapshots must add the VAT rounded for each printed line, just as
    // the return engine does, rather than rounding the invoice as one line.
    final net = <int>[
      charge,
      if (bookedHours > 0) usage,
      for (final _ in rentals) 500000,
      for (final (_, quantity, unit) in sales)
        if (quantity > 0) quantity * unit,
    ].fold<int>(0, (sum, gross) => sum + vatSplit(gross, vatPercent).netCents);
    // The month has finished before its actual usage can be invoiced.
    final issued = DateTime(month.year, month.month + 1, 0);
    final paid = addCalendarDays(issued, 5);
    final paymentId = '$id-payment';
    money.invoices.add(
      Invoice(
        id: id,
        workspaceId: workspaceId,
        memberId: member.id,
        number: '${prefix.toUpperCase()}-$period-${index + 1}', // the series of _series
        issuedAt: issued,
        period: period,
        title: '${words?.title ?? 'Coworking'} · $period',
        // #3981 — the paper the country uses, frozen on the invoice as at
        // issue (A4 stays the unwritten default).
        paper: _paperOf(workspaceId),
        lines: [
          InvoiceLine(
            label: words?.fee ?? 'Workspace membership',
            amountCents: charge,
            vatPercent: vatPercent,
          ),
          if (bookedHours > 0)
            InvoiceLine(
              kind: 'service',
              label: 'Workspace use · $bookedHours hours at \$8/hour',
              quantity: bookedHours,
              amountCents: usage,
              vatPercent: vatPercent,
            ),
          for (final rental in rentals)
            InvoiceLine(
              kind: 'service',
              label:
                  'Exclusive monthly hire · ${workspace.sites.where((s) => s.id == rental.siteId).firstOrNull?.name ?? rental.siteId}',
              amountCents: 500000,
              vatPercent: vatPercent,
            ),
          for (final (label, quantity, unit) in sales)
            if (quantity > 0)
              InvoiceLine(
                kind: 'service',
                label: label,
                quantity: quantity,
                amountCents: quantity * unit,
                vatPercent: vatPercent,
              ),
        ],
        totalCents: amount,
        vatTotals: vatPercent > 0
            ? [
                InvoiceVatTotal(
                  percent: vatPercent,
                  category: 'S',
                  grossCents: amount,
                  netCents: net,
                  vatCents: amount - net,
                ),
              ]
            // #3294 — a sales-tax-free invoice freezes its zero rate too.
            : [
                InvoiceVatTotal(
                  percent: 0,
                  category: 'O',
                  grossCents: amount,
                  netCents: amount,
                  vatCents: 0,
                ),
              ],
        currency: currency,
        memberName: _buyer(member.id).name,
        memberAddress: _buyer(member.id).address,
        workspaceName: name,
        workspaceAddress: workspace.workspaces
            .firstWhere((w) => w.id == workspaceId)
            .address,
        issuerName: name,
        signature: 'demo',
        dueOn: addCalendarDays(issued, 14),
      ),
    );
    _payments((
      id: id,
      memberId: member.id,
      period: period,
      charge: charge,
      extras: [
        if (bookedHours > 0) ('Workspace use · $bookedHours hours', usage),
        for (final _ in rentals) ('Exclusive monthly hire', 500000),
        for (final (label, quantity, unit) in sales)
          if (quantity > 0) (label, quantity * unit),
      ],
      amount: amount,
      issued: issued,
      paid: paid,
      paymentId: paymentId,
    ));
  }

  void _payments(
    ({
      String id,
      String memberId,
      String period,
      int charge,
      List<(String, int)> extras,
      int amount,
      DateTime issued,
      DateTime paid,
      String paymentId,
    })
    values,
  ) {
    final (
      :id,
      :memberId,
      :period,
      :charge,
      :extras,
      :amount,
      :issued,
      :paid,
      :paymentId,
    ) = values;
    money.ledger.add(
      LedgerEntry(
        id: '$id-charge',
        memberId: memberId,
        kind: LedgerKind.charge,
        category: LedgerCategory.subscription,
        amountCents: charge,
        description: words?.fee ?? 'Workspace membership',
        period: period,
        createdAt: issued,
      ),
    );
    // One charge for each line, as the invoice states them: what an invoice holds is told line by line.
    for (final (i, (what, extra)) in extras.indexed) {
      money.ledger.add(
        LedgerEntry(
          id: '$id-services-$i',
          memberId: memberId,
          kind: LedgerKind.charge,
          category: LedgerCategory.service,
          amountCents: extra,
          description: what,
          period: period,
          createdAt: issued,
        ),
      );
    }
    // A future transfer cannot settle an invoice in the current Demo.
    final overdueMonth = DateTime(spec.now.year, spec.now.month - 2);
    final overdue = memberId == 'member-2' &&
        period == yearMonth(overdueMonth.year, overdueMonth.month);
    final reminded = addCalendarDays(issued, 20);
    // #3292 — never a reminder dated after the Demo's now.
    if (overdue && !reminded.isAfter(spec.now)) {
      money.invoiceReminders[id] = [reminded];
    }
    if (paid.isAfter(spec.now) || overdue) return;
    money.ledger.add(
      LedgerEntry(
        id: paymentId,
        memberId: memberId,
        kind: LedgerKind.credit,
        category: LedgerCategory.payment,
        amountCents: amount,
        description: 'Demo bank transfer',
        period: period,
        createdAt: paid,
        occurredOn: paid,
      ),
    );
    money.usePayment(paymentId, amount);
    money.invoiceMatchesStore[id] = InvoiceMatch(
      invoiceId: id,
      paidCents: amount,
      resolution: 'exact',
      paymentLedgerId: paymentId,
      matchedAt: paid,
      byName: 'Demo accounts',
    );
  }

  void _template() {
    final name = spec.name;
    money.pdfTemplate = InvoicePdfTemplate(
      header:
          '''
:::
$name
> WORK · CONNECT · CREATE
|||
INVOICE · {{ number }}
> Issued {{ issued }}
:::
---
:::
{{ workspace }}
> {{ workspace_address }}
|||
Billed to
{{ member }}
> {{ client_address }}
:::''',
      footer: '$name · Thank you for being part of our community.',
      statement: ReportBands(
        header: '$name · Account statement',
        footer: 'Payments and balances shown are demonstration data.',
      ),
      extraDocs: {
        'payments': ReportBands(
          header: '$name · Payment report',
          footer: 'Thank you for your payment.',
        ),
      },
    );
  }

  /// #4880 -- the series the seeded invoices were numbered by (`PREFIX-YYYY-MM-n`, n counting from 1 each month):
  /// the space's one invoice series, so its next invoice follows them; and the buyer an issued invoice names, as the
  /// seeded ones name them.
  void _series() {
    final series = NumberSequence(
      journal: NumberJournal.invoice.wire,
      prefix: '${spec.prefix.toUpperCase()}-',
      datePart: NumberDatePart.yearMonth,
      digits: 1,
      reset: NumberReset.monthly,
      stored: true,
    );
    money.numberSequences[series.journal] = series;
    money.invoiceQueries.buyers.of ??= _buyer;
  }

  /// The buyer an invoice of [memberId] names: the member, at the address the business bills its members at.
  ({String name, String address}) _buyer(String memberId) => (
    name: workspace.memberNames[memberId] ?? 'Demo member',
    address: words?.memberAddress ?? _memberAddress(spec.currency),
  );
}
