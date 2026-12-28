// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What was paid in advance keeps the rate of VAT it was paid with: the pair of lines a final invoice of the Demo carries
// for it once the rate was edited. The Demo's twin of the server's deposit_shares and deposit_rate_pairs.
import 'dart:math';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../../documents/deposit_wording.dart';
import '../../demo_line_prices.dart';

/// What the rate [rateId] was before it was edited, and the invoices that were paid whole by then: the Demo's clock
/// stands still, so a day would not say which came first.
typedef DemoFormerPercent = ({String rateId, double percent, Set<String> paid});

/// What the rates [before] were where [after] changes them, in place or by a version that follows them; [known] is what
/// they were earlier still, [paid] the invoices paid whole by now.
List<DemoFormerPercent> demoFormerPercents(
  List<VatRate> before,
  List<VatRate> after,
  List<DemoFormerPercent> known,
  Set<String> paid,
) => [
  for (final old in before)
    for (final now in after)
      if (now.id == old.id && now.percent != old.percent)
        (rateId: old.id, percent: old.percent, paid: paid)
      else if (now.supersedesId == old.id && now.id != old.id && !before.any((r) => r.id == now.id)) ...[
        (rateId: now.id, percent: old.percent, paid: paid),
        for (final earlier in known)
          if (earlier.rateId == old.id) (rateId: now.id, percent: earlier.percent, paid: earlier.paid),
      ],
];

/// A sold line of the final invoice with the id of its rate, null for a price whose rate was fixed when it was agreed.
typedef DemoRatedLine = ({Map<String, Object?> line, String? rateId});

/// A line that takes a deposit off, the day it was paid, and whether its VAT is dated by the money that came in.
typedef DemoDeducted = ({Map<String, Object?> line, String invoiceId, DateTime paidOn, bool datedByPayment});

/// The amounts of the line snapshot [line], in whole minor units.
({int net, int gross}) _amounts(Map<String, Object?> line) {
  final amounts = (line['commercial']! as Map)['amounts']! as Map;
  return (net: int.parse('${amounts['net_minor']}'), gross: int.parse('${amounts['gross_minor']}'));
}

/// [percent] of [cents], half a cent up.
int _percentOf(int cents, num percent) => (cents * (percent * 100).round() + 5000) ~/ 10000;

/// The sold lines that share a rate, a kind and a basis of the price, and what the deposits left of them.
class _Sold {
  _Sold(this.rateId, this.percent, this.kind, this.basis);

  final String? rateId;
  final num percent;
  final String kind;
  final String basis;

  /// The net of each line, for its own rounding at another rate.
  final List<int> nets = [];
  int net = 0;
  int gross = 0;

  /// The part no deposit has paid yet, from 1 down to 0.
  double left = 1;

  /// What the lines are worth at [other] percent: a price with VAT stays, one without is worth what the order said.
  int worth(num other) => basis == 'gross' ? _gross : nets.fold(0, (sum, n) => sum + n + _percentOf(n, other));
  int _gross = 0;

  /// Counts the amounts of one line in.
  void add(({int net, int gross}) line) {
    nets.add(line.net);
    net += line.net;
    gross += line.gross;
    _gross += line.gross;
  }

  /// Takes out of these lines, at their rate of today, what [paid] says was paid for them at [then] percent.
  ({int net, int gross}) take(({int net, int gross}) paid, num then) {
    final ({int net, int gross}) off;
    if ((left * worth(then)).round() <= 0) {
      // paid whole: exactly what is left goes, so nothing remains of a cent
      off = (net: net, gross: gross);
    } else if (basis == 'gross' || percent == then) {
      final whole = min(paid.gross, gross);
      off = (net: min((whole * 100 / (100 + percent)).round(), net), gross: whole);
    } else {
      final before = min(paid.net, net);
      off = (net: before, gross: min(before + _percentOf(before, percent), gross));
    }
    net -= off.net;
    gross -= off.gross;
    return off;
  }
}

/// The sold lines [sold], together where they share rate, kind and basis; a line without VAT because of who buys or
/// where is no matter of a rate.
List<_Sold> _together(List<DemoRatedLine> sold) {
  final parts = <(String?, num, String, String), _Sold>{};
  for (final (:line, :rateId) in sold) {
    if (line['vat_category'] != 'S') continue;
    final facts = line['commercial']! as Map;
    final goods = facts['supply'] == 'goods' || (facts['charge'] as Map?)?['with'] == 'goods';
    final basis = (facts['unit_price']! as Map)['basis']! as String;
    final percent = line['vat_percent']! as num;
    final kind = goods ? 'goods' : 'service';
    parts.putIfAbsent((rateId, percent, kind, basis), () => _Sold(rateId, percent, kind, basis)).add(_amounts(line));
  }
  return parts.values.toList();
}

/// [cents] paid at [percent] for [kind], shared over the parts [fits] in proportion to what they are worth at that rate:
/// first those of its kind, and none more than it still has. The cents nobody has are the rest.
({Map<_Sold, int> shares, int rest}) _share(List<_Sold> fits, int cents, num percent, String kind) {
  final shares = <_Sold, int>{};
  int has(_Sold p) => (p.left * p.worth(percent)).round();
  var rest = cents;
  for (final same in const [true, false]) {
    var open = [for (final p in fits) if ((p.kind == kind) == same && has(p) > 0) p];
    while (rest > 0 && open.isNotEmpty) {
      final all = open.fold(0, (sum, p) => sum + p.worth(percent));
      final full = open.where((p) => rest * p.worth(percent) > has(p) * all).toList();
      if (full.isNotEmpty) {
        // a part that would give more than it has gives what it has, and the rest is shared again
        for (final p in full) {
          shares[p] = min(rest, has(p));
          rest -= shares[p]!;
        }
        open = open.where((p) => !full.contains(p)).toList();
        continue;
      }
      for (final p in open) {
        shares[p] = rest * p.worth(percent) ~/ all;
      }
      final over = rest - open.fold<int>(0, (sum, p) => sum + shares[p]!);
      final byRemainder = [...open.indexed]
        ..sort((a, b) {
          final order = (rest * b.$2.worth(percent) % all).compareTo(rest * a.$2.worth(percent) % all);
          return order == 0 ? a.$1.compareTo(b.$1) : order;
        });
      for (final (_, p) in byRemainder.take(over)) {
        shares[p] = shares[p]! + 1;
      }
      rest = 0;
    }
  }
  for (final MapEntry(key: p, value: cents) in shares.entries) {
    p.left -= cents / p.worth(percent);
  }
  return (shares: shares, rest: rest);
}

/// The two lines for each part of [deducted] that was paid at a rate which [former] says was edited since: one takes it
/// out of today's rate, the other states it at the rate it was paid with. Empty while no rate changed. The invoice cannot
/// be made where more was paid than a rate has (exceeds), nor where the VAT of a part was already due at the new rate
/// (late).
({List<Map<String, Object?>> lines, bool exceeds, bool late}) demoDepositRatePairs({
  required List<DemoRatedLine> sold,
  required List<DemoDeducted> deducted,
  required List<DemoFormerPercent> former,
  required String language,
  required String currency,
}) {
  final parts = _together(sold);
  // an edited rate, seen from the deposit [d]: what it was then
  Iterable<DemoFormerPercent> formerOf(_Sold part, DemoDeducted d) =>
      former.where((f) => f.rateId == part.rateId && f.percent == d.line['vat_percent']);
  List<_Sold> fitsOf(DemoDeducted d) => [
    if (d.line['vat_category'] == 'S')
      for (final p in parts)
        if (p.percent == d.line['vat_percent'] || formerOf(p, d).isNotEmpty) p,
  ];
  bool changed(_Sold part, DemoDeducted d) => part.percent != d.line['vat_percent'];
  final deposits = [for (final d in deducted) (d: d, fits: fitsOf(d))];
  if (!deposits.any((e) => e.fits.any((p) => changed(p, e.d)))) return (lines: const [], exceeds: false, late: false);
  final order = [...deposits.indexed]
    ..sort((a, b) {
      final byFits = a.$2.fits.length.compareTo(b.$2.fits.length);
      return byFits == 0 ? a.$1.compareTo(b.$1) : byFits;
    });
  final pairs = <Map<String, Object?>>[];
  for (final (_, (:d, :fits)) in order) {
    if (fits.isEmpty) continue;
    final late = fits.any(
      (p) => changed(p, d) && d.datedByPayment && !formerOf(p, d).any((f) => f.paid.contains(d.invoiceId)),
    );
    final (:net, :gross) = _amounts(d.line);
    final percent = d.line['vat_percent']! as num;
    final (:shares, :rest) = _share(fits, -gross, percent, _kindOf(d));
    if (late || rest > 0) return (lines: const [], exceeds: true, late: late);
    var shared = 0;
    var netBefore = 0;
    for (final MapEntry(key: part, value: cents) in shares.entries) {
      // the net of the deposit over its shares, so that together they are the deposit's own
      shared += cents;
      final paid = (net: (2 * -net * shared - gross) ~/ (2 * -gross) - netBefore, gross: cents);
      netBefore += paid.net;
      final off = part.take(paid, percent);
      // a rate that did not change needs no pair: the deposit is taken off beside its line
      if (cents == 0 || !changed(part, d)) continue;
      final said = (id: '${pairs.length}', basis: part.basis, language: language, currency: currency);
      pairs
        ..add(_line(d, (DepositRole.rateOff, part.percent, part.kind), (net: -off.net, gross: -off.gross), said))
        ..add(_line(d, (DepositRole.ratePaid, percent, _kindOf(d)), paid, said));
    }
  }
  return (lines: pairs, exceeds: false, late: false);
}

/// Whether one of the deposits [deducted] was asked at a rate that no line of [sold] has any more and that [former] says
/// one of them had: why the invoice cannot be made where the paid part does not keep its rate.
bool demoDepositRateEdited(List<DemoRatedLine> sold, List<DemoDeducted> deducted, List<DemoFormerPercent> former) =>
    deducted.any((d) {
      final percent = d.line['vat_percent'];
      return !sold.any((s) => s.line['vat_percent'] == percent) &&
          former.any((f) => f.percent == percent && sold.any((s) => s.rateId == f.rateId));
    });

/// What the deposit of [d] was for, goods or a service.
String _kindOf(DemoDeducted d) => ((d.line['commercial']! as Map)['deposit']! as Map)['for']! as String;

/// One line of the pair of [d], written like the line that takes the deposit off: its role with its rate and its kind,
/// its amounts, and how the pair it belongs to is named and written.
Map<String, Object?> _line(
  DemoDeducted d,
  (DepositRole, num, String) part,
  ({int net, int gross}) amounts,
  ({String id, String basis, String language, String currency}) said,
) {
  final facts = (d.line['commercial']! as Map).cast<String, Object?>();
  final (role, percent, kind) = part;
  final (:net, :gross) = amounts;
  return {
    ...d.line,
    'label': depositRateLabel(role, d.paidOn, percent, language: said.language),
    'amount_cents': gross,
    'vat_percent': percent,
    'commercial': {
      ...facts,
      'line_id': '${role.wire}-${said.id}-${facts['line_id']}',
      'unit_price': {
        ...(facts['unit_price']! as Map).cast<String, Object?>(),
        'basis': said.basis,
        'amount': demoAmountText(said.basis == 'gross' ? gross : net, currency: said.currency),
      },
      'amounts': {
        ...(facts['amounts']! as Map).cast<String, Object?>(),
        'net_minor': '$net',
        'tax_minor': '${gross - net}',
        'gross_minor': '$gross',
      },
      'deposit': {...(facts['deposit']! as Map).cast<String, Object?>(), 'role': role.wire, 'for': kind},
    },
  };
}
