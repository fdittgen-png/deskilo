// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3614 (desk M1) — the invoicing home's invoices at the desk: a records
// table (#3606) of customer, number, status, due and open; the filters as
// chips with their counts; the footer adds what is open, one total per
// currency, so the open amount is exactly the open rows. A row opens its
// invoice beside the table; its menu opens the customer or shares the
// invoice's reminder. Several reminders are shared from a selection, one
// after the other, through the reminder queue and its states (the decision
// on #3614): never a "send selected" call. #4492 (M1) — the customers view
// is the same records table (invoicing_customers_table.dart), under the same
// switch.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show DocumentNumber;
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/view_toggle.dart';
import '../../application/receivables.dart';
import '../../application/receivables_answers.dart';
import 'invoicing_all_paid.dart';
import 'invoicing_customers_table.dart';
import 'invoicing_home.dart';
import 'invoicing_home_parts.dart';
import 'invoicing_list.dart';

/// What the desk table does with a row or a selection.
typedef _DeskActions = ({
  ValueChanged<String> openInvoice,
  ValueChanged<String> openCustomer,

  /// Shares the reminder of the invoice [id] (its row's menu).
  ValueChanged<String> remind,

  /// Shares the reminders of the invoices [ids], one after the other.
  ValueChanged<Set<String>> shareReminders,
});

/// The chips, in their order: the owed buckets, what was paid, then the
/// credit notes.
const List<InvoicingFilter> _chips = [
  InvoicingFilter.open,
  InvoicingFilter.notYetDue,
  InvoicingFilter.overdue,
  InvoicingFilter.toConfirm,
  InvoicingFilter.paid,
  InvoicingFilter.creditNotes,
];

class _DeskTable extends StatelessWidget {
  const _DeskTable({
    super.key,
    required this.receivables,
    required this.today,
    required this.mode,
    required this.filter,
    required this.actions,
    this.remindersKnown = true,
    this.holdsUnassigned = const {},
    this.counted = true,
    this.onShown,
  });

  final List<Receivable> receivables;
  final DateTime today;
  final ReminderMode mode;

  /// The chip the table opens with (a legend line or More chose it).
  final InvoicingFilter filter;
  final _DeskActions actions;

  /// False while who holds money is not known: nobody is reminded.
  final bool remindersKnown;

  /// The customers who hold money not assigned: matched, never reminded.
  final Set<String> holdsUnassigned;

  /// False while the list is not read completely: it is not counted.
  final bool counted;

  /// The invoices shown, in their order.
  final ValueChanged<List<String>>? onShown;

  /// Whether [r]'s reminder is shared by hand now.
  bool _remindable(Receivable r) =>
      remindersKnown &&
      !holdsUnassigned.contains(r.customerId) &&
      reminderToShare(r, mode);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final format = appFormatOf(context);
    String signed(Receivable r, int minor) =>
        format.moneyIn(r.currency).formatMinor(minor);
    return RecordsTable<Receivable>(
      key: ValueKey('invoicing-table-${filter.name}'),
      tableId: 'invoicing-home',
      rows: receivables,
      counted: counted,
      keyOf: (r) => r.invoiceId,
      onShown: onShown,
      initialQuery: RecordsQuery(chip: filter.name, sortColumn: 'due'),
      nameOf: (r) => r.number,
      searchText: (r) => '${r.customerName} ${r.number}',
      onOpen: (r) => actions.openInvoice(r.invoiceId),
      empty: Center(child: Text(l.invoicingNothingHere)),
      chips: [
        for (final f in _chips)
          RecordChip(
            id: f.name,
            label: invoicingFilterLabel(l, f),
            keeps: (r) => f.holds(r, today),
          ),
      ],
      // What is open, per currency: the footer's total is the open rows, a
      // refund to pay back below zero.
      amountOf: (r) => r.amountUnknown ? null : (currency: r.currency, minor: r.signedOpenMinor),
      amountColumn: 'open',
      formatAmount: (c, m) => format.moneyIn(c).formatMinor(m),
      columns: [
        RecordColumn(
          id: 'customer',
          label: l.invoicingColCustomer,
          flex: 4,
          hideable: false,
          sortKey: (r) => r.customerName,
          cell: (_, r) => Text(r.customerName, overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'number',
          label: l.invoicingColInvoice,
          kind: RecordColumnKind.documentNumber,
          rank: 0,
          flex: 3,
          sortKey: (r) => DocumentNumber(r.number),
          cell: (_, r) => Text(r.number, overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'status',
          label: l.invoicingColStatus,
          kind: RecordColumnKind.state,
          rank: 0,
          flex: 4,
          sortKey: (r) => invoiceStatusOf(r, today).kind.index,
          cell: (_, r) => invoiceStateCell(l, format, r, today),
        ),
        ...invoiceStateBeside(l, format, today, rows: receivables, invoiceOf: (r) => r),
        RecordColumn(
          id: 'due',
          label: l.invoicingColDue,
          kind: RecordColumnKind.date,
          rank: 1,
          flex: 2,
          sortKey: (r) => r.dueOn ?? r.issuedOn,
          cell: (_, r) => Text(
            // Nobody pays a credit note by a day.
            r.dueOn == null || r.isCreditNote
                ? ''
                : format.dates(DateShape.monthDay).format(r.dueOn!),
          ),
        ),
        // The document's own amount: what a closed invoice or a credit note
        // came to is not told by what is still open of it.
        RecordColumn(
          id: 'amount',
          label: l.invoiceRegisterAmount,
          kind: RecordColumnKind.number,
          rank: 2,
          flex: 3,
          staysBeside: false,
          shownFrom: WindowClass.expanded,
          sortKey: (r) => r.totalMinor,
          cell: (_, r) => Text(signed(r, r.totalMinor)),
        ),
        RecordColumn(
          id: 'open',
          label: l.invoicingColOpen,
          kind: RecordColumnKind.number,
          rank: 0,
          flex: 3,
          sortKey: (r) => r.signedOpenMinor,
          // #4959 -- an amount not known is said, never shown as 0.
          cell: (_, r) => Text(r.amountUnknown
              ? l.invoiceStatusUnverified
              : signed(r, r.signedOpenMinor)),
        ),
      ],
      rowActions: (r) => [
        RecordAction(
          id: 'customer',
          label: l.invoicingColCustomer,
          icon: Icons.person_outline,
          onRun: (r) => actions.openCustomer(r.customerId),
        ),
        if (_remindable(r))
          RecordAction(
            id: 'remind',
            label: l.invoicingActionRemind,
            icon: Icons.notifications_active_outlined,
            onRun: (r) => actions.remind(r.invoiceId),
          ),
      ],
      bulkActions: [
        if (remindersKnown && mode == ReminderMode.byHand)
          RecordBulkAction(
            id: 'remind',
            label: l.invoicingShareRemindersSelected,
            icon: Icons.notifications_active_outlined,
            onRun: actions.shareReminders,
          ),
      ],
      cardBuilder: (context, r) => ListTile(
        title: Text(r.customerName, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          r.isCreditNote ? '${l.acctKindCreditNote} · ${r.number}' : r.number,
        ),
        trailing: Text(r.amountUnknown
            ? l.invoiceStatusUnverified
            : signed(r, r.isCreditNote ? r.totalMinor : r.openMinor)),
      ),
    );
  }
}

/// The home at the desk: [header] (the owed card and "To do") above, taking
/// at most half the page and scrolling inside it, and the [table] filling
/// the rest, so the table keeps its header and footer in sight.
class _DeskLayout extends StatelessWidget {
  const _DeskLayout({required this.header, required this.table});

  final List<Widget> header;
  final Widget table;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Column(
      key: const ValueKey('invoicing-home'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: box.maxHeight * _headerShare),
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(
              left: AppSpacing.md,
              top: AppSpacing.md,
              right: AppSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: header,
            ),
          ),
        ),
        Expanded(child: table),
      ],
    ),
  );
}

/// The most of the page the cards above the table take.
const double _headerShare = 0.5;

/// The cards the desk shows above the table.
typedef InvoicingDeskCards = ({
  Widget owed,
  Widget todo,
  List<Widget>? legalNotes,
});

/// #3614 — the home at the desk: the failed sources, the owed card and
/// "To do" above; the invoices as a records table, narrowed to the "To do"
/// entry chosen ([todo]) until [onClearTodo].
class InvoicingDeskHome extends StatelessWidget {
  const InvoicingDeskHome({
    super.key,
    required this.data,
    required this.actions,
    required this.filter,
    required this.cards,
    required this.onView,
    required this.onShowPaid,
    this.todo,
    this.onClearTodo,
    this.onShown,
    this.byCustomer = false,
  });

  /// Whether the table lists the customers (#3587) rather than the
  /// invoices; both are the records table (#4492).
  final bool byCustomer;

  /// Switches between the customers and the invoices.
  final ValueChanged<InvoicingView> onView;

  /// Opens the list of the paid invoices.
  final VoidCallback onShowPaid;

  final InvoicingHomeData data;
  final InvoicingHomeActions actions;
  final InvoicingFilter filter;
  final InvoicingDeskCards cards;
  final ({TodoKind kind, String title})? todo;
  final VoidCallback? onClearTodo;
  final ValueChanged<List<String>>? onShown;

  @override
  Widget build(BuildContext context) {
    final kind = todo?.kind;
    return _DeskLayout(
      header: [
        for (final s in data.failed) ...[
          InvoicingFailedSource(source: s, onRetry: () => actions.onRetry(s)),
          const SizedBox(height: AppSpacing.sm),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.md,
          children: [
            Expanded(child: cards.owed),
            Expanded(child: cards.todo),
          ],
        ),
        if (cards.legalNotes case final notes?)
          ExpansionTile(
            key: const ValueKey('invoicing-legal-notes'),
            title: Text(context.l10n.invoicingLegalNotes),
            tilePadding: EdgeInsets.zero,
            children: notes,
          ),
        if (todo case (:final title, kind: _))
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: InputChip(
              key: const ValueKey('invoicing-todo-selected'),
              label: Text(title),
              selected: true,
              onDeleted: onClearTodo,
            ),
          ),
      ],
      table: _table(context, kind),
    );
  }

  /// The invoices or the customers as the records table, under the switch
  /// between them.
  Widget _table(BuildContext context, TodoKind? kind) {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(
            start: AppSpacing.md,
            top: AppSpacing.sm,
            end: AppSpacing.md,
          ),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: ViewToggle<InvoicingView>(
              key: const ValueKey('invoicing-view'),
              selected: byCustomer
                  ? InvoicingView.customers
                  : InvoicingView.invoices,
              onChanged: onView,
              options: [
                ViewToggleOption(
                  value: InvoicingView.customers,
                  icon: Icons.people_outline,
                  label: l.invoicingViewCustomers,
                ),
                ViewToggleOption(
                  value: InvoicingView.invoices,
                  icon: Icons.receipt_long_outlined,
                  label: l.featureInvoicing,
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: byCustomer
              ? _customers(kind)
              : _DeskTable(
                  key: ValueKey('invoicing-desk-${kind?.name}'),
                  receivables: _selected(kind).toList(),
                  today: data.today,
                  mode: data.mode,
                  filter: filter,
                  remindersKnown: data.creditsKnown,
                  holdsUnassigned: data.holdsUnassigned,
                  counted: data.listRead,
                  onShown: onShown,
                  actions: (
                    openInvoice: actions.onOpenInvoice,
                    openCustomer: actions.onOpenCustomer,
                    remind: actions.onRemind ?? (_) {},
                    shareReminders: actions.onShareReminders ?? (_) {},
                  ),
                ),
        ),
      ],
    );
  }

  /// The invoices the "To do" entry [kind] counts; all of them when null.
  Iterable<Receivable> _selected(TodoKind? kind) => data.receivables.where(
    (r) =>
        kind == null ||
        todoKindOf(r, data.mode, holdsUnassigned: data.holdsUnassigned) == kind,
  );

  /// The customers who owe — or, from a "To do" entry, those it counts —
  /// one row each, opened on the chip chosen above (none from a "To do").
  Widget _customers(TodoKind? kind) => InvoicingCustomersTable(
    key: ValueKey('invoicing-customers-desk-${kind?.name}'),
    lines: customerLinesByCurrency(
      _selected(kind).where((r) => kind != null || r.isOutstanding),
      today: data.today,
      mode: data.mode,
      holdsUnassigned: data.holdsUnassigned,
    ),
    today: data.today,
    chip: kind == null ? filter : null,
    remindersKnown: data.creditsKnown,
    counted: data.listRead,
    whenEmpty: kind == null && everyInvoicePaid(data.receivables, read: data.listRead)
        ? InvoicingAllPaid(onShowPaid: onShowPaid)
        : null,
    onOpenCustomer: actions.onOpenCustomer,
    onCustomerAction: actions.onCustomerAction,
  );
}
