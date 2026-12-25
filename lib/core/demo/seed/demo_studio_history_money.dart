// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The money of the years behind Studio Brighton: one invoice for each sale of demo_studio_history_seed.dart, and the
// payment that settled it. The studio is registered for no VAT, so nothing is added to a price.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../time/calendar_days.dart';
import '../../time/workspace_calendar.dart' show workspaceLocationOf;
import '../data/demo_money.dart';
import '../demo_space_ids.dart' show demoStudioSpaceId;
import 'demo_session_facts.dart' show demoStudioZone;
import 'demo_session_seed.dart' show demoSessionProducts;
import 'demo_studio_history_seed.dart';

/// The month of [day], as the invoices and the account of a customer name it.
String _monthOf(DateTime day) => yearMonth(day.year, day.month);

/// Midday of [day] in Brighton: the calendar day stays the same wherever the Demo is looked at.
DateTime _noon(DateTime day) =>
    tz.TZDateTime(workspaceLocationOf(demoStudioZone), day.year, day.month, day.day, 12).toUtc();

/// What [sale] is called on its invoice: the class, or the pass as the studio sells it.
String _titleOf(DemoStudioSale sale) {
  String product(String id) => demoSessionProducts[demoStudioSpaceId]!.singleWhere((p) => p.id == id).name;
  return switch (sale.kind) {
    DemoStudioSaleKind.single => demoBrightonClasses.singleWhere((c) => c.id == sale.serviceId).name,
    DemoStudioSaleKind.pass => product('demo-studio-product-ten'),
    DemoStudioSaleKind.trial => product('demo-studio-product-trial'),
    DemoStudioSaleKind.membership => 'Two classes a week',
  };
}

/// The id of the invoice [number] in the studio's books.
String demoStudioInvoiceIdOf(String number) => 'demo-studio-invoice-$number';

final _histories = Expando<DemoStudioHistory>('demo studio history');

/// The years behind the business whose money is [money]; null for every business but the opened studio. Its classes, its
/// customers and what they hold are read from it, so it is worked out once.
DemoStudioHistory? demoStudioHistoryOf(DemoMoney money) => _histories[money];

/// Puts the invoices of [history] into the studio's [money], each with the payment that settled it; one that was never
/// paid stays open. The studio's other pages read the same history from then on.
void seedStudioHistoryMoney(DemoMoney money, DemoStudioHistory history) {
  _histories[money] = history;
  final names = {for (final c in history.customers) c.id: c.name};
  final titles = <(DemoStudioSaleKind, String?), String>{};
  for (final i in history.invoices) {
    final sale = i.sale;
    final id = demoStudioInvoiceIdOf(i.number);
    final title = titles.putIfAbsent((sale.kind, sale.serviceId), () => _titleOf(sale));
    final issued = _noon(i.issuedOn);
    money.invoices.add(
      Invoice(
        id: id,
        workspaceId: demoStudioSpaceId,
        memberId: sale.customerId,
        number: i.number,
        issuedAt: issued,
        // only a membership is the bill of a month; what is sold once belongs to none, and leaves the month to be billed
        period: sale.kind == DemoStudioSaleKind.membership ? _monthOf(i.issuedOn) : null,
        title: title,
        lines: [InvoiceLine(label: title, amountCents: i.totalMinor)],
        totalCents: i.totalMinor,
        currency: i.currency,
        memberName: names[sale.customerId]!,
        memberAddress: '',
        workspaceName: 'Studio Brighton',
        workspaceAddress: '12 Kensington Gardens, BN1 4AL Brighton',
        issuerName: 'Ada',
        signature: 'demo',
        dueOn: addCalendarDays(i.issuedOn, demoStudioPaysWithin),
      ),
    );
    final day = i.paidOn;
    if (day == null) continue;
    final paid = _noon(day);
    final paymentId = 'demo-studio-payment-${i.number}';
    money.ledger.add(
      LedgerEntry(
        id: paymentId,
        memberId: sale.customerId,
        kind: LedgerKind.credit,
        category: LedgerCategory.payment,
        amountCents: i.totalMinor,
        description: day == i.issuedOn ? 'Card' : 'Bank transfer',
        period: _monthOf(day),
        createdAt: paid,
        occurredOn: day,
        // paid on its own invoice, as the desk takes it: no line of the customer's next monthly bill
        allocationMode: 'explicit',
      ),
    );
    money.usePayment(paymentId, i.totalMinor);
    money.invoiceMatchesStore[id] = InvoiceMatch(
      invoiceId: id,
      paidCents: i.totalMinor,
      resolution: MatchResolution.exact.wire,
      paymentLedgerId: paymentId,
      matchedAt: paid,
      byName: 'Ada Lindqvist',
    );
  }
}
