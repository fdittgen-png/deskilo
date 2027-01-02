// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4492 (M1) — the invoicing home's customers at the desk, on the same
// records table as its invoices: a filter, the chips with their counts, the
// footer's total per currency of what the customers shown owe. A row opens
// the customer (so it has no menu of its own); its one action (Remind,
// Confirm, Match) stays a button on the row, as on the customer line before.
// A customer who owes in two currencies
// has a row per currency, so a total never adds two currencies.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/receivables.dart';
import '../../application/receivables_answers.dart';
import 'invoicing_list.dart';
import 'invoicing_words.dart';

/// The chips of the customers' table: the owed buckets. Paid invoices are
/// not a customer's line (the invoices view lists them).
const List<InvoicingFilter> _chips = [
  InvoicingFilter.open,
  InvoicingFilter.notYetDue,
  InvoicingFilter.overdue,
  InvoicingFilter.toConfirm,
];

/// The state of [r] in a table cell: one pill. What goes with it stands in a column of its own ([invoiceStateBeside]).
Widget invoiceStateCell(AppLocalizations l, AppFormat format, Receivable r, DateTime today) {
  final status = invoiceStatusOf(r, today);
  return Align(
    key: ValueKey('invoicing-state-${r.invoiceId}'),
    alignment: AlignmentDirectional.centerStart,
    child: StatusChip(
      label: statusInTwoOf(l, format, r, status, today).state,
      tone: statusToneOf(status.kind),
    ),
  );
}

/// What goes with the state of a row's invoice, in words, as a column of a table: that it is a credit note, its
/// reminder, what is paid of it. The first column to go where the room is short; the row's menu says it then. No column
/// where none of the [rows] has anything to say.
List<RecordColumn<T>> invoiceStateBeside<T>(
  AppLocalizations l,
  AppFormat format,
  DateTime today, {
  required List<T> rows,
  required Receivable Function(T row) invoiceOf,
}) {
  String beside(Receivable r) => statusInTwoOf(l, format, r, invoiceStatusOf(r, today), today).beside;
  return [
    if (rows.any((row) => beside(invoiceOf(row)).isNotEmpty))
      RecordColumn(
        id: 'state-detail',
        label: l.bookingOpenDetails,
        rank: 9,
        flex: 3,
        staysBeside: false,
        cell: (_, row) => Text(
          beside(invoiceOf(row)),
          key: ValueKey('invoicing-state-detail-${invoiceOf(row).invoiceId}'),
          overflow: TextOverflow.ellipsis,
        ),
      ),
  ];
}

/// A customer's one action as a tonal button, or null when there is none
/// (or a reminder while who holds money is not known).
Widget? customerActionOf(
  AppLocalizations l,
  CustomerLine row, {
  required bool remindersKnown,
  required void Function(String customerId, InvoiceAction action) onAction,
}) {
  final action = row.action;
  if (action == null) return null;
  if (action == InvoiceAction.shareReminder && !remindersKnown) return null;
  final label = switch (action) {
    InvoiceAction.shareReminder => l.invoicingActionRemind,
    InvoiceAction.confirmPayment => l.invoicingActionConfirm,
    _ => l.invoicingActionMatch,
  };
  return FilledButton.tonal(
    key: ValueKey('invoicing-customer-action-${row.customerId}'),
    onPressed: () => onAction(row.customerId, action),
    child: Text(label),
  );
}

/// The customer lines of [invoices], one per customer and currency.
List<CustomerLine> customerLinesByCurrency(
  Iterable<Receivable> invoices, {
  required DateTime today,
  required ReminderMode mode,
  Set<String> holdsUnassigned = const {},
}) => [
  for (final line in customerRowsOf(
    invoices,
    today: today,
    mode: mode,
    holdsUnassigned: holdsUnassigned,
  ))
    if (line.owes.byCurrency.length < 2)
      line
    else
      for (final c in line.owes.byCurrency.keys)
        ...customerRowsOf(
          line.invoices.where((r) => r.currency == c),
          today: today,
          mode: mode,
          holdsUnassigned: holdsUnassigned,
        ),
];

/// The customers at the desk, as the records table.
class InvoicingCustomersTable extends StatelessWidget {
  const InvoicingCustomersTable({
    super.key,
    required this.lines,
    required this.today,
    required this.chip,
    required this.remindersKnown,
    this.counted = true,
    this.whenEmpty,
    required this.onOpenCustomer,
    required this.onCustomerAction,
  });

  /// The customers, most urgent first ([customerLinesByCurrency]).
  final List<CustomerLine> lines;
  final DateTime today;

  /// The chip the table opens with; null: none (a "To do" entry narrows).
  final InvoicingFilter? chip;

  /// False while who holds money is not known: no Remind is offered.
  final bool remindersKnown;

  /// False while the list is not read completely: the customers are not counted.
  final bool counted;

  /// What stands in the place of the table when no customer owes anything; null: "Nothing here."
  final Widget? whenEmpty;
  final ValueChanged<String> onOpenCustomer;
  final void Function(String customerId, InvoiceAction action) onCustomerAction;

  static String _keyOf(CustomerLine c) => switch (c.owes.byCurrency.keys) {
    final cs when cs.length == 1 => '${c.customerId}-${cs.first}',
    _ => c.customerId,
  };

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final format = appFormatOf(context);
    String owes(CustomerLine c) => customerOwesTexts(l, format, c).join(' · ');
    return RecordsTable<CustomerLine>(
      key: ValueKey('invoicing-customers-${chip?.name}'),
      tableId: 'invoicing-customers',
      rows: lines,
      counted: counted,
      keyOf: _keyOf,
      initialQuery: RecordsQuery(chip: chip?.name),
      searchText: (c) =>
          '${c.customerName} ${[for (final r in c.invoices) r.number].join(' ')}',
      onOpen: (c) => onOpenCustomer(c.customerId),
      empty: whenEmpty ?? Center(child: Text(l.invoicingNothingHere)),
      chips: [
        for (final f in _chips)
          RecordChip(
            id: f.name,
            label: invoicingFilterLabel(l, f),
            keeps: (c) => c.invoices.any((r) => f.holds(r, today)),
          ),
      ],
      // What the customers shown owe, per currency.
      amountOf: (c) => switch (c.owes.byCurrency.entries) {
        final es when es.length == 1 => (
          currency: es.first.key,
          minor: es.first.value,
        ),
        _ => null,
      },
      amountColumn: 'owes',
      formatAmount: (c, m) => format.moneyIn(c).formatMinor(m),
      columns: [
        RecordColumn(
          id: 'customer',
          label: l.invoicingColCustomer,
          flex: 4,
          hideable: false,
          sortKey: (c) => c.customerName,
          cell: (_, c) => Text(
            c.customerName,
            key: ValueKey('invoicing-customer-${c.customerId}'),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        RecordColumn(
          id: 'invoices',
          label: l.featureInvoicing,
          kind: RecordColumnKind.number,
          rank: 1,
          flex: 2,
          staysBeside: false,
          sortKey: (c) => c.invoices.length,
          cell: (_, c) => Text('${c.invoices.length}'),
        ),
        RecordColumn(
          id: 'oldest',
          label: l.invoicingColOldest,
          kind: RecordColumnKind.state,
          rank: 0,
          flex: 4,
          sortKey: (c) => -(c.daysLate ?? -1),
          cell: (_, c) => invoiceStateCell(l, format, c.invoices.first, today),
        ),
        ...invoiceStateBeside(l, format, today, rows: lines, invoiceOf: (c) => c.invoices.first),
        RecordColumn(
          id: 'owes',
          label: l.invoicingColOwes,
          kind: RecordColumnKind.number,
          rank: 0,
          flex: 3,
          sortKey: (c) =>
              c.owes.byCurrency.values.fold<int>(0, (a, b) => a + b),
          cell: (_, c) => Text(owes(c)),
        ),
        RecordColumn(
          id: 'action',
          label: l.invoicingTodo,
          flex: 3,
          hideable: false,
          cell: (_, c) => Align(
            alignment: AlignmentDirectional.centerStart,
            child:
                customerActionOf(
                  l,
                  c,
                  remindersKnown: remindersKnown,
                  onAction: onCustomerAction,
                ) ??
                const SizedBox.shrink(),
          ),
        ),
      ],
      cardBuilder: (context, c) => ListTile(
        title: Text(c.customerName, overflow: TextOverflow.ellipsis),
        subtitle: Text(l.invoicingInvoiceCount(c.invoices.length)),
        trailing: Text(owes(c)),
      ),
    );
  }
}
