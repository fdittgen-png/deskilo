// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3587 R1-c -- the invoicing home's list: a pinned row (the search field
// when open, the filter chips, the count and the Customers / Invoices
// switch) over one line per customer -- late customers first, with their one
// action -- or one line per invoice with its status in words. Below the
// wide-navigation width only: the desk shows both views as records tables
// (invoicing_desk_table.dart, #4492).
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/personal_theme.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/customer_row.dart';
import '../../../../core/ui/kit/filter_chips.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../../../core/ui/kit/record_card_parts.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../core/ui/kit/two_line_row.dart';
import '../../../../core/ui/view_toggle.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/receivables.dart';
import '../../application/receivables_answers.dart';
import 'invoicing_all_paid.dart';
import 'invoicing_customers_table.dart';
import 'invoicing_words.dart';

/// What the list holds: the open invoices, one bucket of them, the paid
/// and closed ones, or the credit notes.
enum InvoicingFilter {
  open,
  notYetDue,
  toConfirm,
  overdue,
  paid,
  creditNotes;

  /// The filter of an owed bucket (its legend line).
  static InvoicingFilter of(OwedBucket bucket) => switch (bucket) {
    OwedBucket.notYetDue => notYetDue,
    OwedBucket.toConfirm => toConfirm,
    OwedBucket.overdue => overdue,
  };

  /// Whether it lists documents that ended or were given back, never what a
  /// customer owes: such a list has no line per customer.
  bool get documentsOnly => this == paid || this == creditNotes;

  bool holds(Receivable r, DateTime today) => switch (this) {
    open => r.isOutstanding,
    notYetDue => owedBucketOf(r, today) == OwedBucket.notYetDue,
    toConfirm => owedBucketOf(r, today) == OwedBucket.toConfirm,
    overdue => owedBucketOf(r, today) == OwedBucket.overdue,
    paid =>
      !r.isCreditNote && !r.isOutstanding && r.stage != ReceivableStage.draft,
    creditNotes => r.isCreditNote && r.stage != ReceivableStage.draft,
  };
}

/// One line per customer, or one per invoice.
enum InvoicingView { customers, invoices }

/// The chips shown. #4059 — Not yet due has one too: on a phone the
/// summary strip has no line of its own for it.
const List<InvoicingFilter> _chips = [
  InvoicingFilter.open,
  InvoicingFilter.notYetDue,
  InvoicingFilter.overdue,
  InvoicingFilter.toConfirm,
  InvoicingFilter.paid,
  InvoicingFilter.creditNotes,
];

/// The words of the chip of [f], the same on the phone and at the desk.
String invoicingFilterLabel(AppLocalizations l, InvoicingFilter f) => switch (f) {
  InvoicingFilter.open => l.invoicingFilterOpen,
  InvoicingFilter.notYetDue => l.invoicingOwedNotYetDue,
  InvoicingFilter.overdue => l.invoicingFilterOverdue,
  InvoicingFilter.toConfirm => l.journeyStageConfirm,
  InvoicingFilter.paid => l.invoicingFilterPaid,
  InvoicingFilter.creditNotes => l.invoicingFilterCreditNotes,
};

/// What [row]'s customer owes, one text per currency; "You owe" where the
/// business owes them.
List<String> customerOwesTexts(
  AppLocalizations l,
  AppFormat format,
  CustomerLine row,
) => [
  for (final MapEntry(key: currency, value: minor) in row.owes.byCurrency.entries)
    if (minor < 0)
      l.invoicingYouOwe(format.moneyIn(currency).formatMinor(-minor))
    else
      format.moneyIn(currency).formatMinor(minor),
];

class InvoicingList extends StatelessWidget {
  const InvoicingList({
    super.key,
    required this.receivables,
    required this.today,
    required this.mode,
    required this.filter,
    required this.view,
    required this.query,
    required this.searchOpen,
    required this.onFilter,
    required this.onView,
    required this.onOpenInvoice,
    required this.onOpenCustomer,
    required this.onCustomerAction,
    this.todo,
    this.onClearTodo,
    this.holdsUnassigned = const {},
    this.remindersKnown = true,
    this.counted = true,
  });

  final List<Receivable> receivables;
  final DateTime today;
  final ReminderMode mode;
  final InvoicingFilter filter;
  final InvoicingView view;
  final TextEditingController query;
  final bool searchOpen;
  final ValueChanged<InvoicingFilter> onFilter;
  final ValueChanged<InvoicingView> onView;
  final ValueChanged<String> onOpenInvoice;
  final ValueChanged<String> onOpenCustomer;
  final void Function(String customerId, InvoiceAction action) onCustomerAction;

  /// The "To do" entry the list was opened from, with its title: the list
  /// is then exactly what that entry counts, until [onClearTodo].
  final ({TodoKind kind, String title})? todo;
  final VoidCallback? onClearTodo;

  /// The customers matched first and never reminded (`holdsUnassignedMoney`).
  final Set<String> holdsUnassigned;

  /// False while who holds money is not known: no Remind is offered.
  final bool remindersKnown;

  /// False while the list is not read completely: it says so in the place of its count.
  final bool counted;

  bool _selects(Receivable r) => switch (todo) {
    (:final kind, title: _) =>
      todoKindOf(r, mode, holdsUnassigned: holdsUnassigned) == kind,
    null => filter.holds(r, today),
  };

  /// The rows the filter and the search keep.
  List<Receivable> _shown(String text) {
    final q = foldForSearch(text.trim());
    return [
      for (final r in receivables)
        if (_selects(r) &&
            (q.isEmpty ||
                foldForSearch(r.customerName).contains(q) ||
                foldForSearch(r.number).contains(q)))
          r,
    ];
  }

  /// The invoice rows in the order they are drawn: by due day, the paid
  /// ones last paid first, the credit notes last issued first.
  List<Receivable> _sorted(List<Receivable> shown) {
    int key(Receivable r) => filter.documentsOnly
        ? -(r.paidOn ?? r.issuedOn).millisecondsSinceEpoch
        : (r.dueOn ?? r.issuedOn).millisecondsSinceEpoch;
    return [...shown]..sort((a, b) => key(a).compareTo(key(b)));
  }

  /// #3607 — the invoices in the order the list under [key] shows them
  /// (an [InvoicingHome.listKey]): the arrow keys move the open invoice
  /// along it.
  static List<String> orderUnder(GlobalKey key) {
    final list = switch (key.currentWidget) {
      KeyedSubtree(:final InvoicingList child) => child,
      _ => null,
    };
    if (list == null) return const [];
    return [
      for (final r in list._sorted(list._shown(list.query.text))) r.invoiceId,
    ];
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: query,
    builder: (context, value, _) {
      final shown = _shown(value.text);
      final byCustomer =
          view == InvoicingView.customers && !filter.documentsOnly;
      return SliverMainAxisGroup(
        slivers: [
          PinnedHeaderSliver(child: _header(context, shown, byCustomer)),
          SliverPadding(
            padding: const EdgeInsets.only(
              left: AppSpacing.md,
              right: AppSpacing.md,
              bottom: AppSpacing.xl,
            ),
            sliver: SliverToBoxAdapter(
              child: shown.isEmpty && _allPaid(value.text)
                  ? KitCard(child: InvoicingAllPaid(onShowPaid: () => onFilter(InvoicingFilter.paid)))
                  : shown.isEmpty
                  ? KitCard(
                      child: QuietLine(
                        _nothing(context.l10n, value.text.trim().toLowerCase()),
                      ),
                    )
                  : RowList(
                      rows: byCustomer
                          ? _customerRows(context, shown)
                          : _invoiceRows(context, shown),
                    ),
            ),
          ),
        ],
      );
    },
  );

  /// Whether the list of the open invoices is empty because every invoice is paid: nothing was looked for in it with
  /// [text], and no "To do" entry narrows it.
  bool _allPaid(String text) =>
      text.trim().isEmpty && todo == null && !filter.documentsOnly && everyInvoicePaid(receivables, read: counted);

  /// What an empty list says, for the search [q] or the filter chosen.
  String _nothing(AppLocalizations l, String q) {
    if (q.isNotEmpty) return l.invoicingNothingMatches(query.text.trim());
    return switch (filter) {
      InvoicingFilter.overdue => l.invoicingNothingOverdue,
      InvoicingFilter.toConfirm => l.invoicingNothingToConfirm,
      _ => l.invoicingNothingHere,
    };
  }

  Widget _header(
    BuildContext context,
    List<Receivable> shown,
    bool byCustomer,
  ) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final customers = {for (final r in shown) r.customerId}.length;
    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            if (searchOpen)
              AppTextField(
                key: const ValueKey('invoicing-search-field'),
                controller: query,
                label: l.invoicingSearch,
                hint: l.invoicingSearchHint,
                prefixIcon: const Icon(Icons.search),
                autofocus: true,
              ),
            if (todo case (:final title, kind: _))
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: InputChip(
                  key: const ValueKey('invoicing-todo-selected'),
                  label: Text(title),
                  selected: true,
                  onDeleted: onClearTodo,
                  deleteButtonTooltipMessage: MaterialLocalizations.of(context)
                      .closeButtonTooltip,
                ),
              ),
            FilterChips(
              key: const ValueKey('invoicing-filters'),
              options: [
                for (final f in _chips)
                  (
                    value: f,
                    label: invoicingFilterLabel(l, f),
                    key: ValueKey('invoicing-filter-${f.name}'),
                  ),
              ],
              selected: filter,
              onSelected: onFilter,
            ),
            // The count and the switch share one row where they fit (a
            // phone of 390 px and up), so the pinned area is two rows; on the
            // narrowest phones the switch moves under the count.
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  !counted
                      ? l.recordsNotAllRead
                      : l.invoicingCountLine(
                          l.invoicingCustomerCount(customers),
                          filter == InvoicingFilter.creditNotes && todo == null
                              ? l.invoicingCreditNoteCount(shown.length)
                              : l.invoicingInvoiceCount(shown.length),
                        ),
                  key: const ValueKey('invoicing-count'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (!filter.documentsOnly)
                  ViewToggle<InvoicingView>(
                    key: const ValueKey('invoicing-view'),
                    selected: view,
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
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _customerRows(BuildContext context, List<Receivable> shown) {
    final l = context.l10n;
    final format = appFormatOf(context);
    final rows = customerRowsOf(
      shown,
      today: today,
      mode: mode,
      holdsUnassigned: holdsUnassigned,
    );
    return [
      for (final row in rows)
        CustomerRow(
          key: ValueKey('invoicing-customer-${row.customerId}'),
          name: row.customerName,
          caption: _captionOf(context, l, format, row),
          owes: customerOwesTexts(l, format, row),
          onTap: () => onOpenCustomer(row.customerId),
          action: customerActionOf(
            l,
            row,
            remindersKnown: remindersKnown,
            onAction: onCustomerAction,
          ),
        ),
    ];
  }

  /// The line's second line: how many invoices, then what stands out about
  /// the customer in its tone -- late in the due tone, a declared payment in
  /// info, a hold in warning.
  Widget _captionOf(
    BuildContext context,
    AppLocalizations l,
    AppFormat format,
    CustomerLine row,
  ) {
    final t = PersonalTheme.of(context);
    final scheme = Theme.of(context).colorScheme;
    Color tone(StatusTone s) => statusColorsOf(t, s, scheme: scheme).$2;
    final count = l.invoicingInvoiceCount(row.invoices.length);
    final String words;
    final Color? colour;
    if (row.onHold && row.remindersToShare == 0) {
      words = l.invoicingStatusOnHold;
      colour = tone(StatusTone.warn);
    } else if (row.daysLate case final days?) {
      words = row.everyReminderSent
          ? '${l.invoicingDaysLate(days)} · ${l.invoicingEveryReminderSent}'
          : l.invoicingDaysLate(days);
      colour = tone(StatusTone.due);
    } else {
      final first = row.invoices.first;
      final status = invoiceStatusOf(first, today);
      words = statusWordsOf(l, format, first, status, today);
      final kind = statusToneOf(status.kind);
      colour = kind == StatusTone.neutral ? null : tone(kind);
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$count · '),
          TextSpan(
            text: words,
            style: TextStyle(color: colour),
          ),
        ],
      ),
    );
  }

  Widget _chipOf(AppLocalizations l, AppFormat format, Receivable r) {
    final status = invoiceStatusOf(r, today);
    return StatusChip(
      label: statusWordsOf(l, format, r, status, today),
      tone: statusToneOf(status.kind),
    );
  }

  List<Widget> _invoiceRows(BuildContext context, List<Receivable> shown) {
    final l = context.l10n;
    final format = appFormatOf(context);
    final sorted = _sorted(shown);
    return [
      for (final r in sorted)
        TwoLineRow(
          key: ValueKey('invoicing-row-${r.invoiceId}'),
          title: r.customerName,
          caption: RecordCardLine([
            if (r.isCreditNote) CardPart.words(l.acctKindCreditNote),
            CardPart.figure(r.number),
            if (r.dueOn case final due? when !r.isCreditNote)
              CardPart.figure(l.invoicingDueOn(format.dates(DateShape.monthDay).format(due))),
          ]),
          amount: r.amountUnknown // #4959 -- said, never 0
              ? l.invoiceStatusUnverified
              : format
                  .moneyIn(r.currency)
                  .formatMinor(
                    r.isCreditNote || r.stage == ReceivableStage.paid
                        ? r.totalMinor
                        : r.openMinor,
                  ),
          trailing: WholeOnCard(child: _chipOf(l, format, r)),
          onTap: () => onOpenInvoice(r.invoiceId),
        ),
    ];
  }
}
