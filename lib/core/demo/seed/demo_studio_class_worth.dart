// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What each class of Studio Brighton was worth, by the server's rules: for every place the share of the sale that paid for
// it, as charged, VAT included. A pass is replayed use by use in the order the places were taken: a use takes what is left
// of the price divided by the sessions left before it, rounded down, and the one that takes the last session takes all that
// is left; a use given back puts its amount back. So the shares of a sale and what is left of it always make its price.
//
// A teacher's fee by share reads it, and so may every figure about the worth of a class: a history is worked out once.
import 'demo_course_features.dart' show FeeWorth, FeeWorthGap;
import 'demo_studio_history_seed.dart';

/// What the class [classId] of [history] was worth in pence, and what is not in it. A class the history does not have is
/// worth 0 with the gap [FeeWorthGap.unreadable].
FeeWorth demoStudioClassWorth(DemoStudioHistory history, String classId) =>
    demoStudioSalesShared(history).worthOf(classId);

/// The sales of [history] shared out over its classes: a teacher's fee and every figure about the worth read this one.
DemoStudioSalesShared demoStudioSalesShared(DemoStudioHistory history) =>
    _shared[history] ??= DemoStudioSalesShared._(history);

final _shared = Expando<DemoStudioSalesShared>('demo studio worths');

/// What one place takes of the sale that pays for it.
typedef DemoStudioShare = ({DemoStudioSale sale, String classId, int minor});

/// The uses of a sale while it is replayed: when the place was taken and given back, in minutes of the studio's clock.
class _Use {
  _Use(this.classId, {required this.taken, this.givenBack});
  final String classId;
  final int taken;
  final int? givenBack;
}

/// The sales of a history, shared out over the places they pay for.
class DemoStudioSalesShared {
  DemoStudioSalesShared._(DemoStudioHistory history) {
    for (final c in history.classes) {
      _minor[c.id] = 0;
    }
    final invoiced = {for (final i in history.invoices) i.sale};
    for (final MapEntry(key: sale, value: uses) in _usesOf(history).entries) {
      if (sale.kind == DemoStudioSaleKind.single) {
        _shareWhole(sale, uses, invoiced: invoiced.contains(sale));
      } else if (sale.sessions case final sessions?) {
        _shareOut(sale, sessions, uses);
      } else {
        // it is not known how many visits it pays for, so none of them has a share
        for (final u in uses) {
          if (u.givenBack == null) _miss(u.classId, FeeWorthGap.membership);
        }
      }
    }
  }

  /// The worth of each class, and what is not in it.
  final _minor = <String, int>{};
  final _missing = <String, Set<FeeWorthGap>>{};

  final _left = <DemoStudioSale, int>{};

  /// What each place in a class took of its sale, a pass's in the order of the uses.
  final List<DemoStudioShare> shares = [];

  /// What a place given back had taken of its pass, and put back: no part of any worth, but a line and its counter-line
  /// in the list behind it.
  final List<DemoStudioShare> putBack = [];

  /// What the class [classId] was worth, and what is not in it.
  FeeWorth worthOf(String classId) => switch (_minor[classId]) {
    null => (minor: 0, missing: const [FeeWorthGap.unreadable]),
    final minor => (
      minor: minor,
      missing: [...?_missing[classId]]..sort((a, b) => a.wire.compareTo(b.wire)),
    ),
  };

  /// What no class took of [sale] so far. A membership is shared out over none.
  int leftOf(DemoStudioSale sale) => _left[sale] ?? sale.priceMinor;

  /// Names [gap] as missing from the worth of [classId].
  void _miss(String classId, FeeWorthGap gap) => (_missing[classId] ??= {}).add(gap);

  /// Collects the uses of every sale, and names the places nothing pays for.
  Map<DemoStudioSale, List<_Use>> _usesOf(DemoStudioHistory history) {
    final uses = <DemoStudioSale, List<_Use>>{};
    for (final b in history.bookings) {
      final sale = b.paidBy;
      if (sale == null) {
        // as the server asks: a place kept to the end owes its price until something pays, an unpaid invoice included; one
        // the customer cancelled owes nothing
        if (!b.outcome.isCancelled) _miss(b.held.id, FeeWorthGap.toPay);
        continue;
      }
      // a place booked before its pass was bought is taken of it on the day of the sale, before anything booked that day
      final sold = _minuteOf((day: sale.day, minute: 0)), placed = _minuteOf(b.placed);
      final taken = placed < sold ? sold : placed;
      final back = b.givenBack == 0 ? null : _minuteOf(b.cancelled!);
      if (back != null && back <= taken) continue; // given back before it was ever taken of the sale
      (uses[sale] ??= []).add(_Use(b.held.id, taken: taken, givenBack: back));
    }
    // when a coming place was booked is kept nowhere: they follow what is behind the studio, in the order of their classes
    final ahead = _minuteOf((day: history.today, minute: 0));
    for (final c in history.coming) {
      _minor[c.held.id] ??= 0;
      if (c.waiting != null) continue;
      if (c.paidBy case final sale?) {
        (uses[sale] ??= []).add(_Use(c.held.id, taken: ahead));
      } else {
        _miss(c.held.id, FeeWorthGap.toPay);
      }
    }
    return uses;
  }

  /// One place takes the whole of its own sale. Without an invoice nothing paid for it yet, and a second place that names
  /// the same sale has no share anybody could work out.
  void _shareWhole(DemoStudioSale sale, List<_Use> uses, {required bool invoiced}) {
    for (final (i, u) in uses.where((u) => u.givenBack == null).indexed) {
      if (!invoiced) {
        _miss(u.classId, FeeWorthGap.toPay);
      } else if (i > 0) {
        _miss(u.classId, FeeWorthGap.unreadable);
      } else {
        _left[sale] = 0;
        _add(sale, u, sale.priceMinor);
      }
    }
  }

  /// Replays the [uses] of a pass or a trial of [sessions] sessions.
  void _shareOut(DemoStudioSale sale, int sessions, List<_Use> uses) {
    var left = sale.priceMinor, before = sessions;
    final taken = <_Use, int>{};
    // the history counts a use when its class is held, so two places may briefly stand where one session is left: the
    // second waits for the session the first gives back
    final waiting = <_Use>[];
    void take(_Use u) {
      if (before == 0) return waiting.add(u);
      final share = before == 1 ? left : left ~/ before;
      left -= share;
      before--;
      taken[u] = share;
    }

    void giveBack(_Use u) {
      final share = taken.remove(u);
      if (share == null) {
        waiting.remove(u);
        return;
      }
      left += share;
      before++;
      putBack.add((sale: sale, classId: u.classId, minor: share));
      if (waiting.isNotEmpty) take(waiting.removeAt(0));
    }

    final steps = [
      for (final (i, u) in uses.indexed) ...[
        (at: u.taken, back: false, order: i, use: u),
        if (u.givenBack case final at?) (at: at, back: true, order: i, use: u),
      ],
    ]..sort((a, b) {
      if (a.at != b.at) return a.at.compareTo(b.at);
      // what comes back in a minute is there for whoever takes in it
      return a.back != b.back ? (a.back ? -1 : 1) : a.order.compareTo(b.order);
    });
    for (final s in steps) {
      (s.back ? giveBack : take)(s.use);
    }
    _left[sale] = left;
    taken.forEach((u, share) => _add(sale, u, share));
    for (final u in waiting) {
      _miss(u.classId, FeeWorthGap.unreadable);
    }
  }

  /// Gives the class of [use] its [minor] of [sale].
  void _add(DemoStudioSale sale, _Use use, int minor) {
    _minor[use.classId] = (_minor[use.classId] ?? 0) + minor;
    shares.add((sale: sale, classId: use.classId, minor: minor));
  }
}

/// [at] as minutes on one line, so that two moments of the studio's clock compare.
int _minuteOf(DemoStudioMoment at) =>
    DateTime.utc(at.day.year, at.day.month, at.day.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerMinute +
    at.minute;
