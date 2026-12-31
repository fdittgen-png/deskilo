// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Made-up documents: invoices, months and credit notes that nobody thought of, for the rules in test/property.
//
// A document is a short recipe: its lines, how it was paid and what was given back. So one that breaks a rule can lose
// lines until only the cause is left ([smallestOf]), and can be printed as code that is pasted into a test of its own
// ([MadeUpDocument.code]).
//
// Only what the app can issue is made. The amounts of a line, the totals per rate and the credit notes are worked out as
// the server does it (`standalone_invoice_line_v1`, `standalone_invoice_deposit_lines`, `invoice_lines_for`,
// `create_invoice`, `invoice_credit_note_whole_core`, `invoice_credit_note_lines_core`), the lines are read by the app's
// own reader, and [MadeUpDocument.canBeIssued] says what the server refuses.
import 'dart:math';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// Where a made-up business is, the currency it charges in and the rates of its country.
enum MadeUpHome {
  /// France, for the FEC.
  france('FR', 'EUR', [20, 10, 5.5, 2.1]),

  /// Germany, for DATEV.
  germany('DE', 'EUR', [19, 7]),

  /// Portugal, for its SAF-T.
  portugal('PT', 'EUR', [23, 13, 6]),

  /// The United Kingdom, for Sage 50.
  unitedKingdom('GB', 'GBP', [20, 5]),

  /// Rates with a digit after the point, and a currency of its own.
  switzerland('CH', 'CHF', [8.1, 3.8, 2.6]),

  /// A business in France that charges in a currency without digits after the point.
  franceInYen('FR', 'JPY', [20, 10, 5.5, 2.1]),

  /// The same with three digits after the point.
  franceInDinar('FR', 'TND', [20, 10, 5.5, 2.1]);

  const MadeUpHome(this.country, this.currency, this.rates);

  /// The country of the seller.
  final String country;

  /// The currency of every document.
  final String currency;

  /// The rates of VAT, the standard one first.
  final List<double> rates;

  /// How many digits the currency has after the point.
  int get digits => exponentOf(currency);
}

/// Why a line without VAT has none: what the seller is, and who buys.
enum MadeUpSale {
  /// A seller with VAT whose own rate of 0 % is zero-rated.
  zeroRated('vat_registered', ['Z']),

  /// The same, where that rate is exempt.
  exemptAtHome('vat_registered', [
    'E',
  ], reason: 'Exempt, article 261 of the code'),

  /// The same, where it is outside the scope of VAT.
  outsideAtHome('vat_registered', ['O']),

  /// To a business in another member state: a service is the customer's VAT, goods leave free of it.
  toUnionBusiness('vat_registered', ['AE', 'K']),

  /// To a customer outside the Union.
  toAbroad('vat_registered', ['G']),

  /// To a customer who is exempt: every line.
  toExemptBuyer(
    'vat_registered',
    ['E'],
    taxed: false,
    buyerReason: 'Mission, article 151 of the directive',
  ),

  /// To a customer at home who owes the VAT: every line.
  reverseChargeAtHome('vat_registered', ['AE'], taxed: false),

  /// A small business that charges no VAT.
  smallBusiness(
    'exempt',
    ['E'],
    taxed: false,
    sellerReason: 'VAT not applicable, article 293 B of the code',
  ),

  /// A seller outside the scope of VAT, as many associations are.
  outOfScope('not_subject', ['O'], taxed: false);

  const MadeUpSale(
    this.regime,
    this.zeroCategories, {
    this.taxed = true,
    this.reason = '',
    this.sellerReason = '',
    this.buyerReason = '',
  });

  /// The regime of the seller as the server writes it.
  final String regime;

  /// The categories of EN 16931 a line without VAT can have.
  final List<String> zeroCategories;

  /// Whether lines with VAT can stand beside them.
  final bool taxed;

  /// The reason that the rate of 0 % itself carries.
  final String reason;

  /// The reason of a seller who charges no VAT.
  final String sellerReason;

  /// The reason of a customer who pays none.
  final String buyerReason;
}

/// How a document was settled.
enum MadeUpPayment {
  /// Not at all.
  open,

  /// In full; money was paid back where the document gives some back.
  paid,

  /// In part, and the rest is still owed.
  part,

  /// In part, and the rest was given up.
  partAndGivenUp,

  /// With more than was asked, and the rest was kept.
  tooMuch,
}

/// One line of a made-up document.
sealed class MadeUpLine {
  const MadeUpLine();

  /// The line as it is written in Dart.
  String get code;
}

/// A line of an invoice that is written by hand or made from an order: its price for so much of something.
final class Sold extends MadeUpLine {
  const Sold(
    this.quantity,
    this.price, {
    this.per = '1',
    this.vatIncluded = false,
    this.percent = 0,
    this.category = 'S',
  });

  /// How much was sold, as decimal text.
  final String quantity;

  /// What [per] of it costs, a discount already taken off: that is how an order hands it to its invoice.
  final String price;

  /// How much the price is for.
  final String per;

  /// Whether the VAT is in the price.
  final bool vatIncluded;

  /// The rate of VAT.
  final double percent;

  /// The category of EN 16931.
  final String category;

  @override
  String get code =>
      "Sold('$quantity', '$price'${per == '1' ? '' : ", per: '$per'"}${vatIncluded ? ', vatIncluded: true' : ''}"
      '${_vatCode(percent, category)})';
}

/// A line of a final invoice that takes a deposit off again.
final class TakenOff extends MadeUpLine {
  const TakenOff(
    this.deposit,
    this.cents, {
    this.percent = 0,
    this.category = 'S',
  });

  /// Which deposit invoice it takes off: 1 or 2.
  final int deposit;

  /// What the deposit was at this rate, VAT included, above zero.
  final int cents;

  /// The rate of VAT.
  final double percent;

  /// The category of EN 16931.
  final String category;

  @override
  String get code => 'TakenOff($deposit, $cents${_vatCode(percent, category)})';
}

/// A charge of the invoice of a month, at a price with VAT.
final class Charged extends MadeUpLine {
  const Charged(
    this.kind,
    this.cents, {
    this.quantity = 1,
    this.percent = 0,
    this.category = 'S',
  });

  /// What was charged, as the server names it.
  final String kind;

  /// The amount, VAT included.
  final int cents;

  /// How many of it.
  final int quantity;

  /// The rate of VAT.
  final double percent;

  /// The category of EN 16931.
  final String category;

  /// Whether it can be a rental: the server charges one as a service.
  bool get isRental => kind == 'service';

  @override
  String get code =>
      "Charged('$kind', $cents${quantity == 1 ? '' : ', quantity: $quantity'}${_vatCode(percent, category)})";
}

/// What a month takes off its charges.
enum MadeUpCredit {
  /// Money that came in during the month.
  payment('payment'),

  /// What the member laid out for the business.
  expense('expense'),

  /// A credit kept on the account.
  goodwill('adjustment'),

  /// The cancelled charge of a rental, given back in its month at the rate it was charged with.
  cancelledRental('adjustment');

  const MadeUpCredit(this.kind);

  /// The line's kind as the server names it.
  final String kind;
}

/// A credit of the month.
final class Credited extends MadeUpLine {
  const Credited(
    this.credit,
    this.cents, {
    this.percent = 0,
    this.category = 'S',
  });

  /// What the credit is.
  final MadeUpCredit credit;

  /// The amount, above zero.
  final int cents;

  /// The rate of VAT; only a cancelled rental has one.
  final double percent;

  /// The category of EN 16931.
  final String category;

  @override
  String get code => 'Credited($credit, $cents${_vatCode(percent, category)})';
}

String _vatCode(double percent, String category) => [
  if (percent != 0) ', percent: $percent',
  if (category != 'S') ", category: '$category'",
].join();

/// The amounts of one line in the smallest unit of its currency.
typedef _Amounts = ({int net, int tax});

/// A made-up document with everything that belongs to it: the deposit invoices it takes off and what was given back.
class MadeUpDocument {
  MadeUpDocument({
    required this.home,
    required this.sale,
    required this.lines,
    this.payment = MadeUpPayment.open,
    this.givenBack = const {},
  });

  /// Where the seller is.
  final MadeUpHome home;

  /// Why its lines without VAT have none.
  final MadeUpSale sale;

  /// The lines in the order of the document: [Sold] and [TakenOff] of an invoice, [Charged] and [Credited] of a month.
  final List<MadeUpLine> lines;

  /// How the document was settled.
  final MadeUpPayment payment;

  /// What a credit note in part gives back: how much of which line, by its place in [lines].
  final Map<int, String> givenBack;

  /// Whether this is the invoice of a month.
  bool get isMonth => lines.any((line) => line is Charged || line is Credited);

  /// Whether a deposit is taken off.
  bool get takesDepositOff => lines.any((line) => line is TakenOff);

  /// Whether a rental was cancelled in the month and its VAT given back.
  bool get givesRentalBack =>
      lines.any((line) => line is Credited && line.percent > 0);

  /// Whether the month took something off its charges.
  bool get hasCredits => lines.any((line) => line is Credited);

  /// Whether the month took [credit] off its charges.
  bool takesOff(MadeUpCredit credit) =>
      lines.any((line) => line is Credited && line.credit == credit);

  /// Whether a month has nothing but credits.
  bool get chargesNothing => isMonth && !lines.any((line) => line is Charged);

  /// Whether a charge or a sale has no VAT.
  bool get hasLineWithoutVat => lines.any(
    (line) => switch (line) {
      Sold(:final percent) ||
      TakenOff(:final percent) ||
      Charged(:final percent) => percent == 0,
      Credited() => false,
    },
  );

  /// The invoice.
  late final Invoice invoice = _document(
    id: 'invoice',
    number: 'INV-1',
    on: DateTime(2026, 12, 22),
    lines: [for (final (i, line) in lines.indexed) _lineOf(line, 'line-$i')],
  );

  /// The deposit invoices that [invoice] takes off, each paid in full.
  late final List<Invoice> deposits = [
    for (final n in {
      for (final line in lines.whereType<TakenOff>()) line.deposit,
    }.toList()..sort())
      _document(
        id: 'deposit-$n',
        number: 'DEP-$n',
        on: DateTime(2026, 12, n),
        lines: [
          for (final (i, line)
              in lines
                  .whereType<TakenOff>()
                  .where((l) => l.deposit == n)
                  .indexed)
            _commercial(
              id: 'asked-$n-$i',
              label: 'Deposit',
              quantity: '1',
              price: _major(line.cents),
              vatIncluded: true,
              percent: line.percent,
              category: line.category,
              amounts: _split(line.cents, line.percent),
              deposit: const {'role': 'asked', 'for': 'service'},
            ),
        ],
      ),
  ];

  /// The credit note over [givenBack]; null where nothing is given back.
  late final Invoice? partCreditNote = givenBack.isEmpty
      ? null
      : _creditNote('credit-part', 'CN-1', givenBack);

  /// The credit note that gives the whole invoice back. A month has none: it is replaced.
  late final Invoice wholeCreditNote = _creditNote('credit-whole', 'CN-2', {
    for (final (i, line) in lines.indexed)
      i: line is Sold ? line.quantity : '1',
  });

  /// Whether the server gives the invoice back whole: one that asks for nothing has nothing to give back.
  bool get canBeCreditedWhole => !isMonth && invoice.totalCents > 0;

  /// Every document that was issued, in the order of the days.
  List<Invoice> get issued => [...deposits, invoice, ?partCreditNote];

  /// How each of [issued] was settled.
  late final Map<String, InvoiceMatch> matches = {
    for (final deposit in deposits)
      deposit.id: _match(deposit, deposit.totalCents, 'exact'),
    if (_paymentOf(invoice.totalCents) case (:final cents, :final resolution))
      invoice.id: _match(invoice, cents, resolution),
    if (partCreditNote case final note?
        when payment != MadeUpPayment.open && note.totalCents < 0)
      note.id: _match(note, -note.totalCents, 'refunded'),
  };

  /// The money that came in for [issued] less the money paid back: all that a bank account can show.
  int get received => [
    for (final deposit in deposits) deposit.totalCents,
    for (final line in lines.whereType<Credited>())
      if (line.credit == MadeUpCredit.payment) line.cents,
    if (matches[invoice.id] case final match?)
      match.paidCents * (invoice.totalCents < 0 ? -1 : 1),
    if (partCreditNote case final note?) -(matches[note.id]?.paidCents ?? 0),
  ].fold(0, (sum, cents) => sum + cents);

  /// The seller as every document froze it.
  InvoiceParty get seller => InvoiceParty(
    name: 'Test Business',
    street: '4 Test Street',
    city: 'Testville',
    postalCode: '34120',
    country: home.country,
    vatId: sale.regime == 'vat_registered' ? _sellerVatIds[home.country]! : '',
    legalId: _legalIds[home.country]!,
    vatRegime: sale.regime,
    taxExemptionReason: sale.sellerReason,
  );

  /// The customer as every document froze it.
  InvoiceParty get buyer => switch (sale) {
    MadeUpSale.toUnionBusiness => _buyerIn('BE', vatId: 'BE0403170701'),
    MadeUpSale.toAbroad => _buyerIn('NO'),
    MadeUpSale.reverseChargeAtHome => _buyerIn(
      home.country,
      vatId: _sellerVatIds[home.country]!,
    ),
    _ => _buyerIn(home.country),
  };

  InvoiceParty _buyerIn(String country, {String vatId = ''}) => InvoiceParty(
    name: 'Test Customer',
    street: '1 Harbour Road',
    city: 'Testville',
    postalCode: '34120',
    country: country,
    vatId: vatId,
    taxExemptionReason: sale.buyerReason,
  );

  /// Whether the server would issue the document and what was given back of it.
  bool get canBeIssued {
    if (lines.isEmpty) return false;
    if (isMonth) {
      return lines.every((line) => line is Charged || line is Credited) &&
          _rentalsGivenBackWereCharged;
    }
    if (lines.any(
      (line) =>
          line is Sold && (_soldAmounts(line, line.quantity)?.gross ?? 0) <= 0,
    )) {
      return false;
    }
    if (!lines.any((line) => line is Sold)) return false;
    // a deposit takes no more off a rate than was sold at it; net and VAT are rounded once more for each deposit
    if (_groupBelow(invoice.lines, netFloor: -deposits.length)) return false;
    if (invoice.totalCents < 0) return false;
    return givenBack.isEmpty || invoice.totalCents > 0 && _partCanBeGivenBack;
  }

  /// The server gives a rental back in the month that charged it, once and with the amount and the rate of the charge.
  bool get _rentalsGivenBackWereCharged {
    final charged = [
      for (final line in lines.whereType<Charged>())
        if (line.isRental) (line.cents, line.percent, line.category),
    ];
    return lines
        .whereType<Credited>()
        .where((line) => line.credit == MadeUpCredit.cancelledRental)
        .every(
          (line) => charged.remove((line.cents, line.percent, line.category)),
        );
  }

  bool get _partCanBeGivenBack {
    for (final MapEntry(key: i, value: quantity) in givenBack.entries) {
      final line = lines[i];
      if (line is TakenOff) {
        if (quantity != '1') return false;
      } else if (line is Sold) {
        if ((_soldAmounts(line, quantity)?.gross ?? 0) <= 0) return false;
      }
    }
    final note = partCreditNote!;
    return note.totalCents < 0 &&
        !(takesDepositOff &&
            _groupBelow([...invoice.lines, ...note.lines], netFloor: 0));
  }

  /// Whether a rate and category of [of] comes out below zero, or its net below [netFloor].
  bool _groupBelow(List<InvoiceLine> of, {required int netFloor}) =>
      _totalsOf(of)
          .any((total) => total.grossCents < 0 || total.netCents < netFloor);

  /// The document without one of its parts, for each part that can be left out.
  Iterable<MadeUpDocument> get smaller sync* {
    for (var i = 0; i < lines.length; i++) {
      yield _with(
        lines: [
          for (final (n, line) in lines.indexed)
            if (n != i) line,
        ],
        givenBack: {
          for (final MapEntry(:key, :value) in givenBack.entries)
            if (key != i) key > i ? key - 1 : key: value,
        },
      );
    }
    for (final i in givenBack.keys) {
      yield _with(givenBack: {...givenBack}..remove(i));
    }
    if (payment != MadeUpPayment.open) yield _with(payment: MadeUpPayment.open);
  }

  MadeUpDocument _with({
    List<MadeUpLine>? lines,
    Map<int, String>? givenBack,
    MadeUpPayment? payment,
  }) => MadeUpDocument(
    home: home,
    sale: sale,
    lines: lines ?? this.lines,
    payment: payment ?? this.payment,
    givenBack: givenBack ?? this.givenBack,
  );

  /// The document as code for a test of its own.
  String get code => [
    'MadeUpDocument(',
    '  home: $home,',
    '  sale: $sale,',
    '  lines: const [',
    for (final line in lines) '    ${line.code},',
    '  ],',
    if (payment != MadeUpPayment.open) '  payment: $payment,',
    if (givenBack.isNotEmpty)
      '  givenBack: const {${[for (final MapEntry(:key, :value) in givenBack.entries) "$key: '$value'"].join(', ')}},',
    ')',
  ].join('\n');

  // ── as the server writes it ─────────────────────────────────────────────────────────────────────────────────────────

  Invoice _document({
    required String id,
    required String number,
    required DateTime on,
    required List<InvoiceLine> lines,
    String? creditOf,
  }) => Invoice(
    id: id,
    workspaceId: 'business',
    memberId: 'customer',
    number: number,
    issuedAt: on,
    period: isMonth ? '2026-11' : null,
    title: isMonth ? '2026-11' : '2026-12-22',
    lines: lines,
    totalCents: lines.fold(0, (sum, line) => sum + line.amountCents),
    currency: home.currency,
    memberName: buyer.name,
    memberAddress: buyer.street,
    workspaceName: seller.name,
    workspaceAddress: seller.street,
    issuerName: 'Test Issuer',
    signature: 'f' * 64,
    source: isMonth ? 'period' : 'standalone',
    creditOfInvoiceId: creditOf,
    sellerParty: seller,
    buyerParty: buyer,
    vatTotals: _totalsOf(lines),
  );

  /// The totals per rate and category: of the frozen amounts of an invoice, and of what a month charges with the rentals it gives
  /// back. A credit without a rate is money and stays out.
  List<InvoiceVatTotal> _totalsOf(List<InvoiceLine> lines) {
    final groups = <(double, String), _Amounts>{};
    for (final line in lines) {
      if (line.commercial == null &&
          line.amountCents <= 0 &&
          line.vatPercent <= 0) {
        continue;
      }
      final net = line.authoritativeNetCents;
      final before =
          groups[(line.vatPercent, line.vatCategory)] ?? (net: 0, tax: 0);
      groups[(line.vatPercent, line.vatCategory)] = (
        net: before.net + net,
        tax: before.tax + line.amountCents - net,
      );
    }
    final keys = groups.keys.toList()
      ..sort(
        (a, b) => a.$1 == b.$1 ? a.$2.compareTo(b.$2) : b.$1.compareTo(a.$1),
      );
    return [
      for (final (percent, category) in keys)
        InvoiceVatTotal(
          percent: percent,
          category: category,
          grossCents: groups[(percent, category)]!.gross,
          netCents: groups[(percent, category)]!.net,
          vatCents: groups[(percent, category)]!.tax,
          exemptionReason: category == 'E' ? sale.reason : '',
        ),
    ];
  }

  InvoiceLine _lineOf(MadeUpLine line, String id) => switch (line) {
    Sold() => _commercial(
      id: id,
      label: 'Oak table',
      quantity: line.quantity,
      price: line.price,
      per: line.per,
      vatIncluded: line.vatIncluded,
      percent: line.percent,
      category: line.category,
      amounts: _soldAmounts(line, line.quantity) ?? (net: 0, tax: 0),
    ),
    TakenOff() => _commercial(
      id: id,
      label: 'Less deposit invoice no. DEP-${line.deposit}',
      quantity: '1',
      // the price is below zero, not the quantity
      price: _major(-line.cents),
      vatIncluded: true,
      percent: line.percent,
      category: line.category,
      amounts: _split(line.cents, line.percent).negated,
      deposit: {
        'role': 'deducted',
        'for': 'service',
        'invoice_id': 'deposit-${line.deposit}',
      },
    ),
    Charged() => InvoiceLine(
      kind: line.kind,
      label: line.kind == 'subscription' ? '100' : 'Charge',
      quantity: line.quantity,
      amountCents: line.cents,
      vatPercent: line.percent,
      vatCategory: line.category,
    ),
    Credited() => InvoiceLine(
      kind: line.credit.kind,
      label: 'Credit',
      amountCents: -line.cents,
      vatPercent: line.percent,
      vatCategory: line.category,
      text: line.credit == MadeUpCredit.cancelledRental
          ? const {'kind': 'cancelled', 'version': 1}
          : null,
    ),
  };

  InvoiceLine _commercial({
    required String id,
    required String label,
    required String quantity,
    required String price,
    required bool vatIncluded,
    required double percent,
    required String category,
    required _Amounts amounts,
    String per = '1',
    String credits = '',
    Map<String, Object?>? deposit,
  }) => invoiceLineFromSnapshot({
    'kind': 'service',
    'label': label,
    'quantity': 1,
    'amount_cents': amounts.gross,
    'vat_percent': percent,
    'vat_category': category,
    'commercial': {
      'version': 1,
      'line_id': id,
      if (credits.isNotEmpty) 'credits_line_id': credits,
      'quantity': quantity,
      'unit': const {'code': 'piece', 'label': 'piece', 'un_ece_code': 'C62'},
      'unit_price': {
        'amount': price,
        'currency': home.currency,
        'basis': vatIncluded ? 'gross' : 'net',
        'base_quantity': per,
      },
      'supply': category == 'K' ? 'goods' : 'general',
      'tax_facts': {
        'tax_point': '2026-12-22',
        'category': category,
        'vat_percent': percent,
        if (category == 'K')
          'free_of_vat': {
            'kind': 'union',
            'from': home.country,
            'to': 'BE',
            'sender': 'seller',
            'delivered_on': '2026-12-21',
            'day': '2026-12-22',
          },
      },
      'amounts': {
        'currency': home.currency,
        'net_minor': '${amounts.net}',
        'tax_minor': '${amounts.tax}',
        'gross_minor': '${amounts.gross}',
        'rule': 'half_up_per_line',
      },
      'deposit': ?deposit,
    },
  });

  /// The credit note over [quantities] of the lines. The whole of a line gives back exactly its amounts.
  Invoice _creditNote(String id, String number, Map<int, String> quantities) =>
      _document(
        id: id,
        number: number,
        on: DateTime(2026, 12, 28),
        creditOf: invoice.id,
        lines: [
          for (final MapEntry(key: i, value: quantity) in quantities.entries)
            switch (lines[i]) {
              final Sold line => _commercial(
                id: '$id-$i',
                label: 'Oak table',
                quantity: quantity,
                price: line.price,
                per: line.per,
                vatIncluded: line.vatIncluded,
                percent: line.percent,
                category: line.category,
                amounts:
                    (_soldAmounts(line, quantity) ?? (net: 0, tax: 0)).negated,
                credits: 'line-$i',
              ),
              final TakenOff line => _commercial(
                id: '$id-$i',
                label: 'Less deposit invoice no. DEP-${line.deposit}',
                quantity: '1',
                price: _major(-line.cents),
                vatIncluded: true,
                percent: line.percent,
                category: line.category,
                amounts: _split(line.cents, line.percent),
                credits: 'line-$i',
                deposit: {
                  'role': 'deducted',
                  'for': 'service',
                  'invoice_id': 'deposit-${line.deposit}',
                },
              ),
              Charged() || Credited() => throw StateError(
                'a month is replaced, it has no credit note',
              ),
            },
        ],
      );

  /// What [quantity] of [line] costs; null where the server refuses the line because its VAT cannot be split back.
  _Amounts? _soldAmounts(Sold line, String quantity) {
    final q = ExactDecimal.parse(quantity);
    final price = ExactDecimal.parse(line.price);
    final per = ExactDecimal.parse(line.per);
    final amount = AccountingAmount('EUR', 1).roundedQuotient(
      q.units *
          price.units *
          per.denominator *
          BigInt.from(10).pow(home.digits),
      q.denominator * price.denominator * per.units,
      RoundingPolicy.halfUp,
    );
    if (line.vatIncluded) return _split(amount, line.percent);
    // the VAT that a reader who splits the gross finds again
    final rate = ExactDecimal.parse('${line.percent}');
    final tax = AccountingAmount('EUR', 1).roundedQuotient(
      BigInt.from(amount) * rate.units,
      rate.denominator * BigInt.from(100),
      RoundingPolicy.halfUp,
    );
    for (final t in [tax, tax - 1, tax + 1]) {
      if (t >= 0 && vatSplit(amount + t, line.percent).netCents == amount) {
        return (net: amount, tax: t);
      }
    }
    return null;
  }

  _Amounts _split(int gross, double percent) {
    final split = vatSplit(gross, percent);
    return (net: split.netCents, tax: split.vatCents);
  }

  /// [cents] as a price: 1250 -> 12.50.
  String _major(int cents) => minorToText(cents, home.currency);

  /// What came in for a document of [total], or what was paid back; null for nothing.
  ({int cents, String resolution})? _paymentOf(int total) {
    if (payment == MadeUpPayment.open || total == 0) return null;
    if (total < 0) return (cents: -total, resolution: 'refunded');
    final part = max(1, total ~/ 3);
    return switch (payment) {
      MadeUpPayment.part || MadeUpPayment.partAndGivenUp when total > 1 => (
        cents: part,
        resolution: 'under_accepted',
      ),
      MadeUpPayment.tooMuch => (cents: total + 500, resolution: 'over_forced'),
      _ => (cents: total, resolution: 'exact'),
    };
  }

  InvoiceMatch _match(Invoice of, int cents, String resolution) => InvoiceMatch(
    invoiceId: of.id,
    paidCents: cents,
    resolution: resolution,
    matchedAt: DateTime(2026, 12, 29),
    writeoffAt:
        payment == MadeUpPayment.partAndGivenUp &&
            resolution == 'under_accepted'
        ? DateTime(2026, 12, 30)
        : null,
  );
}

extension on _Amounts {
  int get gross => net + tax;

  _Amounts get negated => (net: -net, tax: -tax);
}

const _sellerVatIds = {
  'FR': 'FR40303265045',
  'DE': 'DE136695976',
  'PT': 'PT501964843',
  'GB': 'GB123456789',
  'CH': 'CHE-116.281.710 MWST',
};
const _legalIds = {
  'FR': '30326504500014',
  'DE': 'HRB 12345',
  'PT': '501964843',
  'GB': '01234567',
  'CH': 'CHE-116.281.710',
};

/// [count] documents of businesses in [homes], the same ones for the same [seed]; only those that [where] takes.
List<MadeUpDocument> madeUpDocuments(
  int seed, {
  required int count,
  required List<MadeUpHome> homes,
  bool Function(MadeUpDocument document)? where,
}) {
  final maker = _Maker(Random(seed));
  final made = <MadeUpDocument>[];
  // what the server refuses is thrown away; a maker that finds next to nothing says so instead of running on
  for (var tries = 0; made.length < count; tries++) {
    if (tries > count * 50) {
      throw StateError(
        'only ${made.length} of $count documents in $tries tries',
      );
    }
    final document = maker.document(homes[made.length % homes.length]);
    if (document.canBeIssued && (where?.call(document) ?? true)) {
      made.add(document);
    }
  }
  return made;
}

/// The smallest document that still [fails]: parts are left out as long as one can be. What is left out never makes a document
/// that the server would refuse.
MadeUpDocument smallestOf(
  MadeUpDocument document,
  bool Function(MadeUpDocument document) fails,
) {
  final smaller = document.smaller
      .where((d) => d.canBeIssued && fails(d))
      .firstOrNull;
  return smaller == null ? document : smallestOf(smaller, fails);
}

class _Maker {
  _Maker(this._random);

  final Random _random;

  T _one<T>(List<T> of) => of[_random.nextInt(of.length)];

  bool _chance(int percent) => _random.nextInt(100) < percent;

  MadeUpDocument document(MadeUpHome home) {
    final sale = _one(MadeUpSale.values);
    final rates = ([
      ...home.rates,
    ]..shuffle(_random)).take(1 + _random.nextInt(3)).toList();
    (double, String) vat({bool goods = true}) => sale.taxed && _chance(70)
        ? (_one(rates), 'S')
        : (
            0,
            _one([
              for (final c in sale.zeroCategories)
                if (goods || c != 'K') c,
            ]),
          );
    return _chance(55)
        ? _invoice(home, sale, vat)
        : _month(home, sale, () => vat(goods: false));
  }

  // ── an invoice of its own ───────────────────────────────────────────────────────────────────────────────────────────

  MadeUpDocument _invoice(
    MadeUpHome home,
    MadeUpSale sale,
    (double, String) Function() vat,
  ) {
    final sold = [
      for (var n = 1 + _random.nextInt(8); n > 0; n--) _sold(home, vat()),
    ];
    final lines = <MadeUpLine>[...sold];
    // goods that leave the country free of VAT are not asked a deposit for here
    if (_chance(45) && sold.every((line) => line.category != 'K')) {
      lines.addAll(_deposits(home, sale, sold));
    }
    return MadeUpDocument(
      home: home,
      sale: sale,
      lines: lines,
      payment: _one(MadeUpPayment.values),
      givenBack: _chance(40) ? _givenBack(lines) : const {},
    );
  }

  Sold _sold(MadeUpHome home, (double, String) vat) {
    final whole = _random.nextInt(home.digits == 0 ? 90000 : 900) + 1;
    var price = home.digits == 0 ? '$whole' : '$whole.${_digits(home.digits)}';
    if (_chance(30)) {
      final discount = 1 + _random.nextInt(60);
      price = _rounded(price, 100 - discount, home.digits);
    } else if (_chance(15)) {
      // a price agreed on more exactly than the currency can be paid
      price = home.digits == 0 ? '$whole.${_digits(2)}' : '$price${_digits(2)}';
    }
    final per = _chance(10) ? _one(const ['10', '100', '1000']) : '1';
    final many = per == '1' ? 1 : int.parse(per);
    final (percent, category) = vat;
    return Sold(
      _chance(60)
          ? '${(1 + _random.nextInt(12)) * many}'
          : '${_random.nextInt(12) * many}.${1 + _random.nextInt(9)}${_one(const ['', '5', '25', '333'])}',
      price,
      per: per,
      vatIncluded: _chance(50),
      percent: percent,
      category: category,
    );
  }

  String _digits(int count) =>
      [for (var i = 0; i < count; i++) _random.nextInt(10)].join();

  /// [percent] per cent of [price], rounded to [digits].
  String _rounded(String price, int percent, int digits) {
    final p = ExactDecimal.parse(price);
    final units = AccountingAmount('EUR', 1).roundedQuotient(
      p.units * BigInt.from(percent) * BigInt.from(10).pow(digits),
      p.denominator * BigInt.from(100),
      RoundingPolicy.halfUp,
    );
    final text = '$units'.padLeft(digits + 1, '0');
    return digits == 0
        ? text
        : '${text.substring(0, text.length - digits)}.${text.substring(text.length - digits)}';
  }

  /// One or two deposits, each a share of what is left at every rate.
  Iterable<TakenOff> _deposits(
    MadeUpHome home,
    MadeUpSale sale,
    List<Sold> sold,
  ) sync* {
    final left = {
      for (final total in MadeUpDocument(
        home: home,
        sale: sale,
        lines: sold,
      ).invoice.vatTotals)
        (total.percent, total.category): total.grossCents,
    };
    for (var n = 1; n <= (_chance(35) ? 2 : 1); n++) {
      final share = _chance(5) ? 100 : 5 + _random.nextInt(60);
      for (final key in left.keys.toList()) {
        final cents = left[key]! * share ~/ 100;
        if (cents <= 0) continue;
        left[key] = left[key]! - cents;
        yield TakenOff(n, cents, percent: key.$1, category: key.$2);
      }
    }
  }

  /// Some lines or nearly all, whole or in part; a deposit that was taken off only whole, which takes most of the sale with it.
  Map<int, String> _givenBack(List<MadeUpLine> lines) {
    final many = _chance(50) ? 90 : 50;
    return {
      for (final (i, line) in lines.indexed)
        if (_chance(many))
          i: switch (line) {
            Sold(:final quantity) => _chance(many) ? quantity : _less(quantity),
            _ => '1',
          },
    };
  }

  /// A part of [quantity] with no more digits than it has.
  String _less(String quantity) {
    final q = ExactDecimal.parse(quantity);
    final units = BigInt.one + BigInt.from(_random.nextInt(q.units.toInt()));
    final scale = '${q.denominator}'.length - 1;
    final text = '$units'.padLeft(scale + 1, '0');
    return scale == 0
        ? text
        : '${text.substring(0, text.length - scale)}.${text.substring(text.length - scale)}';
  }

  // ── the invoice of a month ──────────────────────────────────────────────────────────────────────────────────────────

  MadeUpDocument _month(
    MadeUpHome home,
    MadeUpSale sale,
    (double, String) Function() vat,
  ) {
    final unit = pow(10, home.digits).toInt();
    final charges = [
      if (!_chance(8))
        for (var n = 1 + _random.nextInt(6); n > 0; n--) _charged(unit, vat()),
    ];
    final rentals = charges.where((line) => line.isRental).toList();
    final credits = [
      if (charges.isEmpty || _chance(60))
        for (var n = 1 + _random.nextInt(2); n > 0; n--)
          _credited(unit, sale, rentals),
    ];
    return MadeUpDocument(
      home: home,
      sale: sale,
      lines: [...charges, ...credits],
      payment: _one(MadeUpPayment.values),
    );
  }

  int _cents(int unit, int below) => 1 + _random.nextInt(below * unit);

  Charged _charged(int unit, (double, String) vat) {
    final kind = _one(const [
      'subscription',
      'overage',
      'accessories',
      'office',
      'service',
      'package',
      'adjustment',
    ]);
    return Charged(
      kind,
      _cents(unit, 900),
      quantity: kind == 'overage' ? 1 + _random.nextInt(6) : 1,
      percent: vat.$1,
      category: vat.$2,
    );
  }

  /// A credit of the month; one of [rentals] that it gives back is taken out of them.
  Credited _credited(int unit, MadeUpSale sale, List<Charged> rentals) {
    if (rentals.isNotEmpty && _chance(50)) {
      final charge = rentals.removeAt(_random.nextInt(rentals.length));
      return Credited(
        MadeUpCredit.cancelledRental,
        charge.cents,
        percent: charge.percent,
        category: charge.category,
      );
    }
    return Credited(
      _one(const [
        MadeUpCredit.payment,
        MadeUpCredit.expense,
        MadeUpCredit.goodwill,
      ]),
      _cents(unit, 500),
      category: _one([
        for (final c in sale.zeroCategories)
          if (c != 'K') c,
      ]),
    );
  }
}
