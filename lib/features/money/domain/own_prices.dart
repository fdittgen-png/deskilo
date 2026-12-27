// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The terms of one member for a month, put together from what the server answers: the member's statement of that month
// (the share and the half-days it includes), the deal that holds for it and the fee bands. The deal is the one
// member_deal_in names; no price is worked out here that the statement would not charge.
import 'fee_band.dart';
import 'package.dart';
import 'price_negotiation.dart';
import 'service_item.dart';
import 'statement.dart';

/// What a member pays in a month: the prices of their deal where one holds, of the catalogue otherwise.
class OwnPrices {
  const OwnPrices({
    required this.month,
    required this.sharePct,
    required this.includedHalfDays,
    this.feeCents,
    this.extraHalfDayCents,
    this.discountPercent = 0,
    this.items = const {},
    this.dealFrom,
    this.next,
    this.nextFrom,
  });

  /// The first day of the month these prices are for.
  final DateTime month;

  /// The share of the open days the member subscribes to, 0 to 100.
  final int sharePct;

  /// The half-days the share includes in [month].
  final int includedHalfDays;

  /// What is owed every month; null when nobody set a fee for the share.
  final int? feeCents;

  /// What a half-day beyond the included ones costs; null when nobody set it.
  final int? extraHalfDayCents;

  /// The discount of the deal on booked places and accessories, 0 without one.
  final double discountPercent;

  /// The prices the deal names for single items, by kind and id.
  final Map<String, Map<String, int>> items;

  /// The first day the deal that holds applies from; null when no deal holds.
  final DateTime? dealFrom;

  /// The confirmed deal that has not begun yet, and [nextFrom], the first day it applies from.
  final NegotiationDeal? next;
  final DateTime? nextFrom;

  /// Whether something was agreed with the member: a deal holds or is confirmed for later.
  bool get agreed => dealFrom != null || next != null;

  /// Whether the member has a subscription or a fee of their own.
  bool get subscribes => sharePct > 0 || (feeCents ?? 0) > 0;

  /// The price of one [service] for this member.
  int serviceCents(ServiceItem service) => _agreed('services', service.id) ?? service.priceCents;

  /// The price of one [package] for this member.
  int packageCents(Package package) => _agreed('packages', package.id) ?? package.priceCents;

  /// The price the deal names for the item [id] of [kind]; null where it names none.
  int? _agreed(String kind, String id) => items[kind]?[id];

  /// The price of a place or an accessory listed at [cents], less the discount of the deal.
  int supplement(int cents) => discountPercent == 0 ? cents : (cents * (100 - discountPercent) / 100).round();
}

/// The first day a deal valid from [validFrom] applies: a month belongs to one deal, the one that had begun by its first day.
DateTime _dealAppliesFrom(DateTime validFrom) =>
    DateTime(validFrom.year, validFrom.month + (validFrom.day == 1 ? 0 : 1));

/// The terms of a member for the month of [month] from their [statement] of it, the fee [bands] and their [deals]; null
/// deals: the business has Price negotiations switched off, so a stored deal does not apply.
OwnPrices ownPricesOf({
  required DateTime month,
  required Statement statement,
  required List<FeeBand> bands,
  PriceNegotiation? deals,
}) {
  final first = DateTime(month.year, month.month);
  final active = deals?.active;
  // the reader names a first deal that has not begun as the active one
  final holds = active != null && !_dealAppliesFrom(active.validFrom).isAfter(first);
  final deal = holds ? active : null;
  final next = holds ? deals?.next : active;
  // a band is what tells a price nobody set from one set to nothing
  final band = feeBandFor(bands, statement.subscriptionPct);
  return OwnPrices(
    month: first,
    sharePct: statement.subscriptionPct,
    includedHalfDays: statement.includedHalfDays,
    feeCents: deal?.feeCents ?? band?.feeCents,
    extraHalfDayCents: deal?.overageFeeCents ?? band?.overageFeeCents,
    discountPercent: deal?.discountPercent ?? 0,
    items: deal?.items ?? const {},
    dealFrom: deal == null ? null : _dealAppliesFrom(deal.validFrom),
    next: next,
    nextFrom: next == null ? null : _dealAppliesFrom(next.validFrom),
  );
}
