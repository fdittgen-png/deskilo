// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo till's pure parts: #4476 -- what it does as the server does (0965, 0966): a line's price is the item's unless
// the right and a reason change it, or a discount within the business's limit; a finalized receipt is printed again as
// its next copy, and the same request answers the same copy (exact, in minor units and millionths). With them the frozen
// line it keeps, a tender with a new state, and the gaps in an offline session's numbers.
import 'dart:math' show pow;

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/money/domain/till_keypad.dart';
import '../../../features/money/domain/till_quantity.dart';
import '../../codes/dk_code.dart';
import 'till/demo_till_domain.dart';

/// A refusal as the server words it: its code, and its reason (and limit) as the JSON detail.
PostgrestException demoTillRefused(String code, String message, {String? reason, int? max}) => PostgrestException(
  message: message,
  code: code,
  details: reason == null ? null : '{"reason":"$reason"${max == null ? '' : ',"max":$max'}}',
);

const _million = 1000 * 1000;

/// The Demo business's `counter.max_discount_percent`, and whether its cashier holds the right to change a price at the
/// till (the Demo's owner does).
class DemoTillPricing {
  const DemoTillPricing({this.maxDiscountPercent = demoMaxDiscountPercent, this.mayChangePrice = true, this.deposits = const {'demo-item-bottle'}, this.priceReasons = const {'other', 'goodwill', 'damaged'}, this.mayApproveDiscounts = false, this.approvers = const []});

  /// #4575 -- whether the cashier holds approveCounterDiscounts (a discount above the limit without asking anyone), and
  /// whom they may ask otherwise, each with the PIN that approves.
  final bool mayApproveDiscounts;
  final List<DemoApprover> approvers;

  /// #4537 -- the codes of the reasons a changed price may name: the built-in ones of that use (kBuiltinCashReasons).
  final Set<String> priceReasons;

  /// #4478 -- the items some item is sold with as its deposit: the syrup's glass bottle (#4487).
  final Set<String> deposits;

  static const demoMaxDiscountPercent = 10;
  final int maxDiscountPercent;
  final bool mayChangePrice;
}

/// #4574 -- a weighed item sold by price, as the server reads it: the quantity the amount asked gives at the item's own
/// price ([listed]), never the one sent; an amount not above zero, or one asked at another price or brought back, refused.
TillLine demoTillAskedLine(TillLine l, int listed) {
  final asked = l.askedMinor;
  if (asked == null) return l;
  if (l.price != null || l.discount != null || l.returned) {
    throw demoTillRefused(DkCode.dkl02, 'only a weighed item is sold by price, at its own price', reason: 'asked_item');
  }
  final quantity = tillQuantityForAmount(listed, asked);
  if (quantity == null) throw demoTillRefused(DkCode.dkl02, 'an amount asked is above zero', reason: 'asked_amount');
  return l.withQuantity(quantity);
}

/// The unit price of [l] in minor units: the item's [listed] one, another with the right and a reason, or a discount
/// within the [pricing]'s limit; refused as the server refuses it.
/// #4478 -- what a line amounts to in minor units: [unitPrice] times its quantity, negated for a deposit brought back,
/// refused as the server refuses a return ([index] names the line).
int demoTillLineAmount(TillLine l, int unitPrice, int amount, DemoTillPricing pricing, {required int index}) {
  if (!l.returned) return amount;
  // as the server says it: the missing line in the refusal's detail
  if (!pricing.deposits.contains(l.itemId)) {
    throw PostgrestException(message: 'receipt_essentials_missing', code: DkCode.dkl02, details: 'line_${index}_returned');
  }
  if (l.price != null || l.discount != null) {
    throw PostgrestException(message: 'receipt_essentials_missing', code: DkCode.dkl02, details: 'line_${index}_returned_price');
  }
  if (!pricing.mayChangePrice) throw demoTillRefused(DkCode.dkn01, 'not allowed to return a deposit', reason: 'deposit_return');
  return -amount;
}

int demoTillUnitPrice(TillLine l, int listed, DemoTillPricing pricing,
    {required int minorDigits, bool approved = false}) {
  final maxDiscountPercent = pricing.maxDiscountPercent;
  final discount = l.discount;
  if (discount != null) {
    if (l.price != null) throw demoTillRefused(DkCode.dkl02, 'a discount or a price, not both', reason: 'price_and_discount');
    final pct = tillMillionths(discount);
    if (pct == null || pct <= 0 || pct > 100 * _million) throw demoTillRefused(DkCode.dkl02, 'a discount is a percentage', reason: 'discount');
    if (pct > maxDiscountPercent * _million && !approved) {
      throw demoTillRefused(DkCode.dkn01, 'beyond the limit', reason: 'discount_limit', max: maxDiscountPercent);
    }
    return (listed * (100 * _million - pct) / (100 * _million)).round();
  }
  final price = l.price == null ? null : tillMillionths(l.price!);
  if (price == null) return listed;
  final minor = (price * pow(10, minorDigits) / _million).round();
  if (minor == listed) return listed;
  if (!pricing.mayChangePrice) throw demoTillRefused(DkCode.dkn01, 'not allowed to change a price', reason: 'price');
  final code = l.priceReasonCode;
  if (code != null && !pricing.priceReasons.contains(code)) {
    throw demoTillRefused(DkCode.dkl13, 'this reason is not on the business\'s list', reason: 'reason_unknown');
  }
  // a coded reason's name stands for words not typed, as the server takes it (1025)
  if (code == null && (l.priceReason ?? '').trim().isEmpty) throw demoTillRefused(DkCode.dkl02, 'a changed price needs its reason', reason: 'price_reason');
  return minor;
}

/// The copies printed of each receipt, and the copy each request printed.
class DemoTillCopies {
  final Map<String, int> _count = {};
  final Map<String, int> _byRequest = {};

  int copy(String requestId, String receiptId, {required bool finalized}) {
    final again = _byRequest[requestId];
    if (again != null) return again;
    if (!finalized) throw demoTillRefused(DkCode.dkl04, 'only a finalized receipt has copies', reason: 'receipt');
    final n = (_count[receiptId] ?? 0) + 1;
    _count[receiptId] = n;
    return _byRequest[requestId] = n;
  }
}

/// The line a Demo receipt freezes: its gross and tax at [vatPercent], in [currency].
Map<String, Object?> demoTillFrozenLine(TillLine l, int gross, int tax, {required num vatPercent,
    required String currency}) => {
  'kind': 'goods',
  'label': l.name,
  'amount_cents': gross,
  'vat_percent': vatPercent,
  'commercial': {
    'version': 1,
    'quantity': l.quantity,
    'unit': {'code': l.unit, 'label': l.unit},
    'amounts': {'currency': currency, 'net_minor': '${gross - tax}', 'tax_minor': '$tax', 'gross_minor': '$gross', 'rule': 'half_up_per_line'},
  },
  // #4573 -- as the server freezes it (1053): the age the cashier confirmed, and who did
  if (l.ageConfirmed != null) 'age_confirmed': {'min_age': l.ageConfirmed, 'by': 'demo-member'},
};

/// [t] with a new state, reconciliation or provider reference.
CounterBookTender demoTenderWith(CounterBookTender t, {String? state, String? reconciliation, String? providerRef}) => CounterBookTender(
  id: t.id,
  part: t.part,
  kind: t.kind,
  amountMinor: t.amountMinor,
  state: state ?? t.state,
  reconciliation: reconciliation ?? t.reconciliation,
  providerKey: t.providerKey,
  providerRef: providerRef ?? t.providerRef,
);

/// The numbers missing below the highest one an offline session sent.
List<int> demoOfflineGaps(List<OfflineSaleRow> rows) {
  final seen = {for (final r in rows) r.seq};
  final top = seen.fold<int>(0, (a, b) => a > b ? a : b);
  return [for (var n = 1; n <= top; n++) if (!seen.contains(n)) n];
}

// #4575 -- the Demo till's approvals of a discount above the limit, as counter_discount_approve_v1 gives them (1055): a
// supervisor who holds the right and types their PIN approves this sale at the revision the till shows, this item and
// at most this percent; a wrong PIN is counted, and five of them lock that supervisor's approvals.
/// Whom the Demo cashier may ask, each with the PIN that approves.
typedef DemoApprover = ({TillApprover who, String pin});

/// The approvals a Demo till gives: its pricing's approvers and, as the till drafts its sales, the revision of each.
mixin DemoApprovals implements TillDiscountApprovalPort {
  DemoTillPricing get pricing;

  /// The Demo's lockout: the default of `security.badge_lockout_failures`.
  static const lockAfter = 5;

  final Map<String, int> _revisions = {};
  final Map<String, ({String receiptId, String itemId, int percent})> _given =
      {};
  final Map<String, int> _wrong = {};

  /// #4576 -- every approval asked of a supervisor, as the server keeps them: the sale, the item, the percent, who was
  /// asked and whether it was given.
  final List<({String receiptId, String itemId, String percent, String approverMemberId, bool given})>
      demoApprovalLog = [];

  /// #4576 -- an approval [given] or refused by [approverMemberId] for [receiptId]'s [itemId] at [percent], as the Demo's
  /// Saturday seeds it.
  void seedApproval({
    required String receiptId,
    required String itemId,
    required String percent,
    required String approverMemberId,
    required bool given,
  }) =>
      demoApprovalLog.add(
        (receiptId: receiptId, itemId: itemId, percent: percent, approverMemberId: approverMemberId, given: given),
      );

  void _logAsk(TillApprovalAsk ask, {required bool given}) => seedApproval(
    receiptId: ask.receiptId,
    itemId: ask.itemId,
    percent: ask.percent,
    approverMemberId: ask.approverMemberId,
    given: given,
  );

  /// [revision], drafted for the sale [receiptId]: what an approval of it must name.
  int demoDrafted(String receiptId, int revision) =>
      _revisions[receiptId] = revision;

  /// What the PIN [memberId] typed comes to: null when it is [right], a wrong one is counted, and after [lockAfter]
  /// wrong ones every approval of theirs at this till is locked, whatever it is for.
  TillApprovalRefusal? demoCountPin(String memberId, {required bool right}) {
    final wrong = _wrong[memberId] ?? 0;
    if (wrong >= lockAfter) return TillApprovalRefusal.locked;
    if (right) return null;
    _wrong[memberId] = wrong + 1;
    return TillApprovalRefusal.wrongPin;
  }

  @override
  Future<List<TillApprover>> approvers(String workspaceId) async => [
    for (final a in pricing.approvers) a.who,
  ];

  @override
  Future<TillApproval> approve(String workspaceId, TillApprovalAsk ask) async {
    if (_revisions[ask.receiptId] != ask.revision) {
      throw const PostgrestException(
        message: 'this receipt changed meanwhile',
        code: DkCode.dkl10,
      );
    }
    final asked = pricing.approvers
        .where((a) => a.who.memberId == ask.approverMemberId)
        .firstOrNull;
    if (asked == null) {
      return const TillApprovalRefused(TillApprovalRefusal.notAllowed);
    }
    final refused = demoCountPin(ask.approverMemberId, right: ask.pin == asked.pin);
    if (refused != null) {
      if (refused == TillApprovalRefusal.wrongPin) _logAsk(ask, given: false);
      return TillApprovalRefused(refused);
    }
    final id = 'demo-approval-${_given.length + 1}';
    _given[id] = (
      receiptId: ask.receiptId,
      itemId: ask.itemId,
      percent: tillMillionths(ask.percent) ?? 0,
    );
    _logAsk(ask, given: true);
    return TillApproved(id);
  }

  /// Whether [line]'s approval covers its discount in the sale [receiptId].
  bool demoApprovalCovers(TillLine line, String receiptId) {
    final given = _given[line.discountApproval];
    final pct = line.discount == null ? null : tillMillionths(line.discount!);
    return given != null &&
        pct != null &&
        given.receiptId == receiptId &&
        given.itemId == line.itemId &&
        given.percent >= pct;
  }
}

/// #4819 -- the gross and tax of frozen [lines], by their rate, the highest rate first.
Map<num, ({int gross, int tax})> demoTillRatesOf(List<Map<String, Object?>> lines) {
  final by = <num, ({int gross, int tax})>{};
  for (final l in lines) {
    final rate = l['vat_percent'] as num? ?? 0;
    final amounts = ((l['commercial'] as Map?)?['amounts'] as Map?) ?? const {};
    final gross = int.tryParse('${amounts['gross_minor']}') ?? 0;
    final tax = int.tryParse('${amounts['tax_minor']}') ?? 0;
    final r = by[rate];
    by[rate] = (gross: (r?.gross ?? 0) + gross, tax: (r?.tax ?? 0) + tax);
  }
  return Map.fromEntries(by.entries.toList()..sort((a, b) => b.key.compareTo(a.key)));
}

/// #4819 -- a receipt's tax breakdown: one entry per rate of [rates].
List<Map<String, Object?>> demoTillBreakdown(Map<num, ({int gross, int tax})> rates) => [
  for (final e in rates.entries)
    {
      'percent': e.key,
      'category': 'S',
      'gross_minor': '${e.value.gross}',
      'net_minor': '${e.value.gross - e.value.tax}',
      'tax_minor': '${e.value.tax}',
    },
];
