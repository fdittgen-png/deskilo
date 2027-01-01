// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4558 — the invoices' sources of the workspace workbook, kept apart from
// `workspace_export_sources.dart` so neither file outgrows its length budget.
// [workspaceExportSources] spreads them in place: the order is unchanged.
import 'workspace_export_sources.dart';

/// The invoices, their maturities and their last sending.
const List<ExportSource> workspaceMoneyExportSources = [
  ExportSource(
    'invoices',
    headers: {
      'id': 'number',
      'member_id': 'member',
      'total_cents': 'total',
      'replaces_number': 'replaces',
      'details': 'detailed',
      'vat_totals': 'vat_by_rate',
      'lines': 'line',
      'issuer_name': 'issued_by',
      'credit_of_invoice_id': 'credits',
    },
    sheets: ['Invoices', 'Invoice lines'],
    columns: {
      'id',
      'number',
      // #3850 — the language and conventions frozen at issue.
      'document_language',
      'format_locale',
      // #3852 — the paper set at issue.
      'paper',
      'member_id',
      'period',
      'issued_at',
      'total_cents',
      'currency',
      'voided_at',
      'replaces_number',
      'details',
      'kind',
      'title',
      'vat_totals',
      'lines',
      'issuer_name',
      // #4558 — the invoice a credit note credits, by its number.
      'credit_of_invoice_id',
      // How the order behind the invoice will be paid; empty when none is known.
      'payment_method',
    },
  ),
  ExportSource(
    'invoice_maturities',
    headers: {'invoice_id': 'number'},
    sheets: ['Invoices'],
    columns: {'invoice_id', 'due_on'},
  ),
  ExportSource(
    'invoice_transmissions',
    headers: {'invoice_id': 'number', 'sent_at': 'last_sent_at'},
    sheets: ['Invoices'],
    columns: {'invoice_id', 'sent_at'},
    partial: 'the last sending time of each invoice only',
  ),
];

/// The sales orders' sources written after the others: the days the seller promised to ship each order and line, the
/// payments recorded from an order before its invoice, the parts in which credit notes were paid back, the kinds of
/// charge that quotes and orders can bear, what the customers call the items, and their codes on the units delivered.
/// [workspaceExportSources] spreads them at its end, so no earlier sheet moves.
const List<ExportSource> workspaceOrderExportSources = [
  ExportSource.everyColumn('customer_order_ship_dates'),
  ExportSource.everyColumn('customer_order_payments'),
  ExportSource.everyColumn('credit_note_refunds'),
  ExportSource.everyColumn('charge_codes'),
  ExportSource.everyColumn('customer_item_codes'),
  ExportSource.everyColumn('goods_delivery_line_codes'),
  ExportSource.everyColumn('customer_quote_deposits'),
];

/// The files a business brought from another system, and their lines: the key there beside the record made here.
const List<ExportSource> workspaceTakeOnExportSources = [
  ExportSource.everyColumn('take_on_batches'),
  ExportSource.everyColumn('take_on_rows'),
];

/// The money of the till: what arrived at the bank, in cash and by card, the bills it paid, and the limits for small
/// businesses somebody confirmed to be passed only because the till counts. [workspaceExportSources] spreads them in place.
const List<ExportSource> workspaceTillExportSources = [
  ExportSource.everyColumn('till_deposit_matches'),
  ExportSource.everyColumn('till_card_matches'),
  ExportSource.everyColumn('bank_line_recorded_parts'),
  ExportSource.everyColumn('counter_goods_short'),
  ExportSource.everyColumn('till_bill_payments'),
  ExportSource.everyColumn('small_business_till_told'),
];
