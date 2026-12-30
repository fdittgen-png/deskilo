// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the money of an invoice of the Demo stands, also of one that was taken into a collective invoice: the only place there
// that follows an invoice to the one that collects its money. The orders, their deposits, the final invoice and the projects all
// ask here, as every reader of the server asks invoice_standing.
import 'dart:math';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../demo_money.dart';
import 'demo_payment_apply.dart' show DemoInvoiceBalance, demoInvoiceBalance;

/// What became of one invoice, as `invoice_standing` answers it: the invoice that collects its money (null while it stands
/// alone), the state in the word its order says, and what of its own amount was paid, is open and was given up. A part payment
/// of a collective invoice is not divided among those in it: [divided] is then false and the whole amount stays open.
typedef DemoInvoiceStanding = ({Invoice? collector, String state, int paid, int open, int givenUp, bool divided});

/// The invoice that collects the money of [invoice], the way followed to its end; null while it stands alone. An invoice met
/// before ends the way, so a circle cannot loop.
Invoice? _collectorOf(DemoMoney money, Invoice invoice) {
  final seen = {invoice.id};
  var at = invoice;
  while (true) {
    final next = money.invoices.where((i) => i.id == at.settledByInvoiceId).firstOrNull;
    if (next == null || !seen.add(next.id)) return at.id == invoice.id ? null : at;
    at = next;
  }
}

/// The state of [invoice] with its [balance] and what is [open] of it, in the word an order says.
String _stateOf(Invoice invoice, DemoInvoiceBalance balance, int open) => switch (balance) {
  _ when invoice.isVoided => 'void',
  _ when open > 0 => balance.paid > 0 ? 'partly' : 'unpaid',
  // the credit notes are what the total is less than the amount the invoice was issued with
  _ when balance.total <= 0 && balance.total < invoice.totalCents => 'credited',
  _ => balance.givenUp > 0 ? 'given_up' : 'paid',
};

/// Where the money of [invoice] stands in [money].
DemoInvoiceStanding demoInvoiceStanding(DemoMoney money, Invoice invoice) {
  final collector = _collectorOf(money, invoice);
  final asked = collector ?? invoice;
  final balance = demoInvoiceBalance(money, asked);
  final open = max(0, balance.total - balance.paid - balance.givenUp);
  final state = _stateOf(asked, balance, open);
  if (collector == null) {
    final counts = !invoice.isVoided;
    return (
      collector: null,
      state: state,
      // an overpayment pays what is owed, no more
      paid: counts ? max(0, min(balance.paid, balance.total)) : 0,
      open: counts ? open : 0,
      givenUp: balance.givenUp,
      divided: true,
    );
  }
  final own = demoInvoiceBalance(money, invoice).total;
  return (
    collector: collector,
    state: state,
    paid: state == 'paid' ? own : 0,
    open: state == 'unpaid' || state == 'partly' ? own : 0,
    givenUp: state == 'given_up' ? own : 0,
    divided: state != 'partly' && (state != 'given_up' || balance.paid <= 0),
  );
}

/// The collective invoice of [standing] as a page names it, by the names of `invoice_collective_json`; null for an invoice
/// that stands alone. Whoever sees the orders of a Demo business sees its invoices, so the way to it is always named.
Map<String, Object?>? demoCollectiveJson(DemoInvoiceStanding standing) => switch (standing.collector) {
  final c? => {'invoice_id': c.id, 'number': c.number, 'divided': standing.divided},
  null => null,
};

/// The payment of an order with the invoice [invoice], by the names of `customer_order_payment`: the state follows the
/// invoice that collects the money, the amounts are those of the order's own.
Map<String, Object?> demoOrderInvoiceJson(DemoMoney money, Invoice invoice) {
  final standing = demoInvoiceStanding(money, invoice);
  return {
    'state': standing.state,
    'invoice_id': invoice.id,
    'paid_minor': standing.paid,
    'open_minor': standing.open,
    'given_up_minor': standing.givenUp,
    'collective': ?demoCollectiveJson(standing),
  };
}

/// What a project still waits for of [invoice], as `project_overview` counts it: a payment that waits for its approval is
/// off what is due on an invoice that stands alone, and a rest that was given up was never paid.
int demoProjectDue(DemoMoney money, Invoice invoice) {
  final standing = demoInvoiceStanding(money, invoice);
  if (standing.collector != null) return standing.open + standing.givenUp;
  final balance = demoInvoiceBalance(money, invoice);
  return balance.toCollect + balance.givenUp;
}
