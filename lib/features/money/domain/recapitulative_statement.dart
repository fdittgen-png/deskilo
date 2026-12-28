// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import '../../../core/text/csv.dart';
import 'customer_vat_number.dart' show vatIdPrefixOf;

/// What a line of the list holds: goods sold inside the Union, or services the customer owes the VAT on.
enum RecapitulativeKind {
  goods,
  services;

  /// The word of the CSV.
  String get word => name;
}

/// #2354 — one line of the recapitulative statement (EU sales list):
/// the services a seller reverse-charged (category AE, Directive art. 196)
/// or the goods it sold without VAT (category K, art. 138) to one customer
/// VAT number in one month. Art. 262(1)(c) makes the list
/// mandatory whenever AE is used for services: the DES in France, the
/// Zusammenfassende Meldung in Germany, modelo 349 in Spain.
class RecapitulativeLine {
  const RecapitulativeLine({
    required this.period,
    required this.country,
    required this.vatNumber,
    required this.customer,
    required this.netCents,
    required this.invoices,
    this.kind = RecapitulativeKind.services,
  });

  /// `yyyy-MM`: of services the month the invoice was issued in, of goods the month the return states them in.
  final String period;

  /// The member-state prefix of the customer's VAT number (Greece `EL`).
  final String country;

  /// The number without its prefix, letters and digits only.
  final String vatNumber;
  final String customer;

  /// The amount without VAT (no VAT is charged: net = gross).
  final int netCents;

  /// How many documents contributed.
  final int invoices;

  /// Whether the line is about goods or services: a customer who bought both in a month has a line for each.
  final RecapitulativeKind kind;
}

/// The customer's VAT number as the list wants it: the prefix (Greece
/// `EL`) and the number, letters and digits only — the twin of
/// `public.vies_vat_parts`.
({String country, String number}) _vatNumberParts(
  String vatId,
  String country,
  TaxReferenceSet reference,
) {
  var v = vatId.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
  String prefix;
  if (RegExp('^[A-Z]{2}').hasMatch(v)) {
    prefix = v.substring(0, 2);
    v = v.substring(2);
  } else {
    prefix = euCountryCode(country, reference: reference);
  }
  return (country: vatIdPrefixOf(prefix), number: v);
}

/// The reverse-charged net amount of the work on buildings abroad in [invoice]. It is taxed where the building stands (art. 47), and the
/// list holds only the services that follow the customer (art. 44).
int _buildingsAbroad(Invoice invoice) => invoice.lines.fold(0, (sum, line) => switch (line.commercial) {
  CommercialLineV1(:final placeCountry, :final amounts) when line.vatCategory == uncl5305ReverseCharge && placeCountry.isNotEmpty =>
    sum + amounts.netMinor,
  _ => sum,
});

/// What [invoice] adds to the list: its services on the day it was issued, its goods on the day each line froze, which is the one
/// the return states them on. A credit note counts on its own day.
Iterable<({RecapitulativeKind kind, DateTime on, int cents})> _amountsOf(Invoice invoice) sync* {
  final services = invoice.vatTotals
      .where((t) => t.category == uncl5305ReverseCharge)
      .fold(0, (sum, t) => sum + t.netCents) - _buildingsAbroad(invoice);
  if (services != 0) yield (kind: RecapitulativeKind.services, on: invoice.issuedAt, cents: services);
  for (final line in invoice.lines.where((l) => l.sellsInsideUnion && l.authoritativeNetCents != 0)) {
    final on = invoice.isCreditNote ? invoice.issuedAt : line.goodsFreeOfVat?.day ?? invoice.issuedAt;
    yield (kind: RecapitulativeKind.goods, on: on, cents: line.authoritativeNetCents);
  }
}

/// The list of the days in `[from, to)`: what every issued, not voided document adds
/// ([_amountsOf]), summed per month, customer number and kind.
/// A credit note's amount is negative and reduces its month's line.
List<RecapitulativeLine> recapitulativeStatement(
  Iterable<Invoice> invoices, {
  required DateTime from,
  required DateTime to,
  required TaxReferenceSet reference,
}) {
  final sums = <String, ({RecapitulativeLine line, Set<String> ids})>{};
  for (final invoice in invoices) {
    if (invoice.isVoided) continue;
    final buyer = invoice.buyerParty;
    final parts = _vatNumberParts(
      buyer?.vatId ?? '',
      buyer?.country ?? '',
      reference,
    );
    final customer = buyer == null
        ? invoice.memberName
        : (buyer.company.isNotEmpty ? buyer.company : buyer.name);
    for (final (:kind, :on, :cents) in _amountsOf(invoice)) {
      if (on.isBefore(from) || !on.isBefore(to)) continue;
      final period = yearMonth(on.year, on.month);
      final key = '$period|${parts.country}|${parts.number}|${kind.word}';
      final before = sums[key];
      final ids = {...?before?.ids, invoice.id};
      sums[key] = (
        line: RecapitulativeLine(
          period: period,
          country: parts.country,
          vatNumber: parts.number,
          customer: before?.line.customer ?? customer,
          netCents: (before?.line.netCents ?? 0) + cents,
          invoices: ids.length,
          kind: kind,
        ),
        ids: ids,
      );
    }
  }
  final lines = [for (final e in sums.values) e.line]
    ..sort((a, b) {
      final p = a.period.compareTo(b.period);
      if (p != 0) return p;
      final c = a.country.compareTo(b.country);
      if (c != 0) return c;
      final n = a.vatNumber.compareTo(b.vatNumber);
      return n != 0 ? n : a.kind.index.compareTo(b.kind.index);
    });
  return lines;
}

/// The list as CSV (RFC 4180, `;`-free): period, the member state, the
/// customer's VAT number, the customer, the amount in the currency's
/// major unit with a dot, the number of documents, goods or services. The header names are
/// fixed so an accountant's import can rely on them. The customer's name is
/// kept as text in a spreadsheet ([csvText]).
String recapitulativeCsv(
  List<RecapitulativeLine> lines, {
  int minorDigits = 2,
}) {
  String field(String v) =>
      v.contains(RegExp('[",\n\r]')) ? '"${v.replaceAll('"', '""')}"' : v;
  String amount(int cents) {
    final negative = cents < 0;
    final abs = cents.abs().toString().padLeft(minorDigits + 1, '0');
    final major = abs.substring(0, abs.length - minorDigits);
    final minor = abs.substring(abs.length - minorDigits);
    return '${negative ? '-' : ''}$major${minorDigits > 0 ? '.$minor' : ''}';
  }

  final b = StringBuffer(
    'period,country,vat_number,customer,amount,documents,kind\r\n',
  );
  for (final l in lines) {
    b
      ..write(
      [
        l.period,
        l.country,
        l.vatNumber,
        field(csvText(l.customer, keepSignedDigits: true)),
        amount(l.netCents),
        '${l.invoices}',
        l.kind.word,
      ].join(','),
    )
      ..write('\r\n');
  }
  return b.toString();
}
