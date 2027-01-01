// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2365 (DATEV 3b) — DATEV derives the tax from the revenue account, so each
// rate books to its own automatic account (SKR03 8400 for 19 %, 8300 for
// 7 %; SKR04 4400 and 4300), never the gross of two rates on one. The
// SKR04 plan's defaults are rows of their own (`datev/<role>@SKR04`).
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';


/// The automatic revenue account of the rate [percent] in [reference]'s
/// German [chart]: [base] for the standard rate and wherever the chart names
/// no account for the rate's group.
String datevRevenueAt(
  TaxReferenceSet reference,
  double percent,
  String base, {
  required String country,
  String chart = 'SKR03',
}) {
  final home = country;
  final group = reference.groupOfRate(home, percent, 'S');
  if (group.isEmpty || group == 'standard') return base;
  return datevChartAccount(reference, chart, 'revenue:$group', country: home) ?? base;
}

/// The DATEV row of [role] in [chart]: `datev/<role>@SKR04` in the SKR04
/// plan, `datev/<role>` in SKR03; null where the reference has none.
String? datevChartAccount(
  TaxReferenceSet reference,
  String chart,
  String role, {
  required String country,
}) {
  final skr04 = chart.trim().toUpperCase() == 'SKR04';
  final row = reference
      .resolved(null)
      .lookup(
        TaxDomain.accountMap,
        country,
        skr04 ? 'datev/$role@SKR04' : 'datev/$role',
      );
  return (row?.value as AccountMapValue?)?.account;
}

/// The automatic revenue account of the rate group [group] in [chart]: the
/// chart's own revenue account [standard] for the standard rate (and for a
/// rate the reference puts in no group), the chart's `revenue:<group>` row
/// otherwise; null where the chart names none.
String? datevAutomaticRevenue(
  TaxReferenceSet reference,
  String chart,
  String group,
  String standard, {
  required String country,
}) => group.isEmpty || group == 'standard'
    ? standard
    : datevChartAccount(reference, chart, 'revenue:$group', country: country);

/// The BU-Schlüssel of the rate group [group]: the `datev/tax:<group>` row's
/// tax code; null where the reference holds none.
String? datevGroupTaxKey(
  TaxReferenceSet reference,
  String group, {
  required String country,
}) {
  final row = reference
      .resolved(null)
      .lookup(
        TaxDomain.accountMap,
        country,
        'datev/tax:$group',
      );
  final code = (row?.value as AccountMapValue?)?.taxCode ?? '';
  return code.isEmpty ? null : code;
}

/// Where one position of a rate is booked: the revenue account and the
/// BU-Schlüssel the row carries ('' on an automatic account).
typedef DatevRevenueTarget = ({String account, String taxKey});

/// One part of a document's sale: [cents] on [account] with [taxKey].
typedef DatevRevenuePart = ({String account, String taxKey, int cents});

/// #2365 — what [invoice] charges per revenue account and BU-Schlüssel of its
/// rates: its positions summed per target, each rate less the deposit taken
/// off it (#5850). The parts add up to `chargesCents` and are below zero on a
/// credit note; a target that comes to nothing is left out.
List<DatevRevenuePart> datevRevenueParts(
  Invoice invoice,
  DatevRevenueTarget Function(double percent) targetAt,
) {
  final parts = <DatevRevenueTarget, int>{};
  for (final line in invoice.bookedLines.supplies) {
    final target = targetAt(line.vatPercent);
    parts[target] = (parts[target] ?? 0) + line.amountCents;
  }
  return [
    for (final MapEntry(key: target, value: cents) in parts.entries)
      if (cents != 0) (account: target.account, taxKey: target.taxKey, cents: cents),
  ];
}
