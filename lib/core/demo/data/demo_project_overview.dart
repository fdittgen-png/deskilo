// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where a project of the Demo stands, by the rules of the server's `project_overview`: every amount before VAT is the
// one its line on an invoice comes to, and how far a sale is follows from the draft and the invoice it is on.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show Invoice;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactDecimal;

import '../../format/decimal_input.dart';
import 'demo_money.dart';
import 'demo_project_documents.dart' show DemoProjectBooks;
import 'money/demo_invoice_standing.dart' show demoProjectDue;
import 'money/standalone/demo_standalone_domain.dart' show StandaloneInvoiceCommands;

/// How far a time or a sale is, in the server's words.
const demoEntryReady = 'ready',
    demoEntryInReview = 'in_review',
    demoEntryInvoiced = 'invoiced',
    demoEntryNotBillable = 'not_billable';

/// How far the entry [e] is by the server's `project_entry_state`; null for one that is neither time nor a sale. It is on
/// a draft of [sales] as long as its own line stands there. The drafts are asked only when the entry names one.
String? demoProjectEntryState(Map<String, Object?> e, StandaloneInvoiceCommands Function() sales) {
  if (e['kind'] != 'Time' && e['kind'] != 'Sale') return null;
  final open = e['billable'] == false ? demoEntryNotBillable : demoEntryReady;
  if (e['invoice'] == null) return open;
  final commands = sales();
  // drafts that cannot be looked into are taken as holding what was put on them
  if (commands is! DemoStandaloneInvoiceCommands) return demoEntryInReview;
  final draft = commands.drafts[e['invoice']], line = e['invoice_line'];
  if (draft == null || line != null && !draft.draft.lines.any((l) => l.lineId == line)) return open;
  return draft.invoiceId == null ? demoEntryInReview : demoEntryInvoiced;
}

/// How far a sale is.
enum _SaleState { planned, ready, inReview, invoiced, paid, onVoidInvoice }

/// An invoice as the figures need it: whether it still stands, and what is due on it.
typedef _Issued = ({bool stands, int due});

/// The sales of a project in minor units by how far they are, how many entries are on an invoice that stands no longer,
/// and what is due on those that do; [invoices] are the ids of all of them.
typedef _Sales = ({Map<_SaleState, int> by, int onVoidInvoice, int unpaid, Set<String> invoices});

/// The figures of the [project] with the entries [work], as the server answers them. [at] is now, and the day it is in
/// the business; amounts have [decimals] decimals. The drafts are asked of [books] only when an entry is on one; the
/// orders and bills they hold are in the figures too. The costs and the margin are named only to a person who manages
/// purchases ([buys]). The [books] say what an entry with the VAT in its price comes to before VAT.
Map<String, Object?> demoProjectOverview(
  Map<String, Object?> project,
  List<Map<String, Object?>> work, {
  required ({DateTime now, String today}) at,
  required int decimals,
  required DemoProjectBooks books,
  required bool buys,
}) {
  int saleOf(Map<String, Object?> e) =>
      e['sell_gross'] == true ? books.netOf?.call(e) ?? 0 : demoProjectAmount(e, 'sell', decimals);
  final sold = _salesOf(work, at.today, saleOf, books.sales);
  final (:orders, unpaid: due, :elsewhere) = books.orderFigures(sold.invoices);
  final bills = books.billFigures(), other = elsewhere + bills.elsewhere;
  final done = sold.by.entries.fold<int>(0, (sum, s) => _done.contains(s.key) ? sum + s.value : sum);
  final budget = _minorOf(project['budget'], decimals);
  return {
    'closed_on': ?project['closed_on'],
    'hours_planned': ?project['hours'],
    'minutes_posted': work
        .where((e) => e['kind'] == 'Time' && !_isPlanned(e, at.today))
        .fold<int>(0, (sum, e) => sum + (e['minutes']! as int)),
    'sales_budget': ?budget,
    'budget_state': ?_budgetState(done, budget),
    'sales': {
      'planned': sold.by[_SaleState.planned] ?? 0,
      'ready': sold.by[_SaleState.ready] ?? 0,
      'in_review': sold.by[_SaleState.inReview] ?? 0,
      'invoiced': sold.by[_SaleState.invoiced] ?? 0,
      'paid': sold.by[_SaleState.paid] ?? 0,
    },
    if (sold.onVoidInvoice > 0) 'on_void_invoice': sold.onVoidInvoice,
    'unpaid': sold.unpaid + due,
    'orders': ?orders,
    if (other > 0) 'in_other_currency': other,
    'next': ?_nextEvent(work, at),
    if (buys)
      ..._costsOf(
        work,
        at.today,
        decimals,
        done: done + (orders?['invoiced'] ?? 0),
        budget: _minorOf(project['cost_budget'], decimals),
        bills: bills,
      ),
  };
}

/// The states of what was sold and not only planned: they count against the budget and make the margin.
const _done = {_SaleState.ready, _SaleState.inReview, _SaleState.invoiced, _SaleState.paid};

/// Whether the entry [e] is dated after [today].
bool _isPlanned(Map<String, Object?> e, String today) => (e['day']! as String).compareTo(today) > 0;

/// The times and sales of [work] by how far they are on [today], each at what [saleOf] says it comes to before VAT.
_Sales _salesOf(
  List<Map<String, Object?>> work,
  String today,
  int Function(Map<String, Object?> e) saleOf,
  DemoStandaloneInvoiceCommands Function() sales,
) {
  final issued = <String, _Issued>{};
  // null for work that is not billable: it is no sale
  _SaleState? stateOf(Map<String, Object?> e) {
    final state = demoProjectEntryState(e, sales);
    if (state == demoEntryNotBillable) return null;
    if (state == demoEntryReady) return _isPlanned(e, today) ? _SaleState.planned : _SaleState.ready;
    final commands = sales();
    final invoice = commands.drafts[e['invoice']]?.invoiceId;
    if (invoice == null) return _SaleState.inReview;
    final standing = issued[invoice] ??= _issued(commands.money, invoice);
    if (!standing.stands) return _SaleState.onVoidInvoice;
    return standing.due > 0 ? _SaleState.invoiced : _SaleState.paid;
  }

  final by = <_SaleState, int>{};
  var onVoidInvoice = 0;
  for (final e in work.where((e) => e['kind'] == 'Time' || e['kind'] == 'Sale')) {
    final state = stateOf(e);
    if (state == null) continue;
    by[state] = (by[state] ?? 0) + saleOf(e);
    if (state == _SaleState.onVoidInvoice) onVoidInvoice++;
  }
  final unpaid = issued.values.where((i) => i.stands).fold<int>(0, (sum, i) => sum + i.due);
  return (by: by, onVoidInvoice: onVoidInvoice, unpaid: unpaid, invoices: issued.keys.toSet());
}

/// What [work] cost up to [today] against its [budget], and the margin it leaves of the sales [done]; [bills] are the bills
/// that no work names. A cost typed with VAT is counted and stands in no sum; while there is one, no margin is named.
Map<String, Object?> _costsOf(
  List<Map<String, Object?>> work,
  String today,
  int decimals, {
  required int done,
  required int? budget,
  required ({int net, int withVat, int elsewhere}) bills,
}) {
  final spent = work.where((e) => const {'Time', 'Sale', 'Purchase'}.contains(e['kind']) && !_isPlanned(e, today));
  final cost = spent.fold<int>(bills.net, (sum, e) => sum + demoProjectAmount(e, 'cost_net', decimals));
  final withVat = spent.where((e) => e['cost'] != null).length + bills.withVat;
  return {
    'cost_budget': ?budget,
    'cost': cost,
    'costs_with_vat': withVat,
    if (withVat == 0) 'margin': done - cost,
    'cost_state': ?_budgetState(cost, budget),
  };
}

/// How the invoice [id] of [money] stands: voided or credited in full it stands no longer; in a collective invoice it does.
_Issued _issued(DemoMoney money, String id) {
  final Invoice invoice = money.invoices.firstWhere((i) => i.id == id);
  final credits = money.invoices.where((c) => c.creditOfInvoiceId == id && !c.isVoided);
  final credited = credits.fold(0, (sum, c) => sum - c.totalCents);
  final stands = !invoice.isVoided &&
      (credits.isEmpty || credited < invoice.totalCents);
  return (stands: stands, due: demoProjectDue(money, invoice));
}

/// The server's word for [spent] against [budget], both in minor units; null without a budget.
String? _budgetState(int spent, int? budget) => switch (budget) {
  null => null,
  final limit => spent > limit ? 'over' : 'within',
};

/// The first event of [work] still to come that is not done; null when there is none. One without an hour counts for
/// its whole day and stands before the hours of that day. What it does not say has no key.
Map<String, Object?>? _nextEvent(List<Map<String, Object?>> work, ({DateTime now, String today}) at) {
  DateTime? timeOf(Map<String, Object?> e) => switch (e['at_time']) {
    final String time => DateTime.parse(time),
    _ => null,
  };
  bool toCome(Map<String, Object?> e) => switch (timeOf(e)) {
    final time? => !time.isBefore(at.now),
    null => (e['day']! as String).compareTo(at.today) >= 0,
  };
  final coming = [
    for (final e in work)
      if (e['kind'] == 'Event' && e['done_on'] == null && toCome(e)) e,
  ]..sort((a, b) {
      final day = (a['day']! as String).compareTo(b['day']! as String);
      if (day != 0) return day;
      final time = switch ((timeOf(a), timeOf(b))) {
        (null, null) => 0,
        (null, _) => -1,
        (_, null) => 1,
        (final a?, final b?) => a.compareTo(b),
      };
      return time != 0 ? time : '${a['id']}'.compareTo('${b['id']}');
    });
  if (coming.isEmpty) return null;
  return {
    for (final key in const ['id', 'label', 'day', 'at_time', 'minutes', 'worker']) key: ?coming.first[key],
  };
}

/// What the entry [e] comes to at its price under [key], in minor units: its quantity times the price; 0 without one.
int demoProjectAmount(Map<String, Object?> e, String key, int decimals) =>
    _minorOf(e[key], decimals, quantity: demoProjectQuantity(e)) ?? 0;

/// How much of it the entry [e] is, as its line on a document says: the hours of a time, the quantity of a sale, else one.
String demoProjectQuantity(Map<String, Object?> e) =>
    e['kind'] == 'Time' ? _hours(e['minutes']! as int) : '${e['quantity'] ?? 1}';

/// [quantity] times [amount] in minor units, rounded once and half away from zero as the server rounds; null without an
/// amount. None is negative.
int? _minorOf(Object? amount, int decimals, {String quantity = '1'}) {
  if (amount == null) return null;
  final price = ExactDecimal.parse(withoutEmptyDecimals('$amount')), count = ExactDecimal.parse(quantity);
  final whole = price.units * count.units * BigInt.from(10).pow(decimals);
  final part = price.denominator * count.denominator;
  return ((whole * BigInt.two + part) ~/ (part * BigInt.two)).toInt();
}

/// [minutes] as hours in decimal text with six places, as the server's `round(minutes / 60.0, 6)`.
String _hours(int minutes) {
  // millionths of an hour in the minutes past the hour: rem / 60 * 10^6, rounded
  final rest = (minutes % 60 * 50000 + 1) ~/ 3;
  return '${minutes ~/ 60}.${rest.toString().padLeft(6, '0')}';
}
