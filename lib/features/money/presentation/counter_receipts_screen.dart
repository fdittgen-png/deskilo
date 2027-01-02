// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4185 (CS2) -- the counter's receipts: the sales the till made and their corrections, each as it was frozen, with
// what can still be done to it. A sale is shared as the immutable document it is and is corrected by a NEW receipt; a
// correction is what money is given back and goods are taken back against, each its own act. On top stand the sales the
// card paid that have no receipt, each with its two ways out, then those whose card answer was lost.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/money_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/inline_banner.dart';
import '../../../core/ui/kit/kit_card.dart';
import '../../../core/ui/kit/master_list_page.dart';
import '../../../core/ui/kit/records_table.dart';
import '../../../core/ui/kit/status_chip.dart';
import '../../../core/ui/loading_view.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/counter_book.dart';
import '../domain/counter_hanging.dart';
import '../domain/till_drawer.dart' show DrawerTill;
import '../providers/counter_book_providers.dart';
import '../providers/counter_hanging_providers.dart';
import '../providers/till_drawer_providers.dart' show tillDrawerProvider;
import 'counter_receipt_acts.dart';
import 'counter_receipt_view.dart' show showCounterReceiptSheet;
import 'widgets/purchase_labels.dart';

class CounterReceiptsScreen extends ConsumerWidget {
  const CounterReceiptsScreen({super.key, required this.workspaceId});

  /// The open business; null while it is being read.
  final String? workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = this.workspaceId;
    // #4795 slice 8 -- a Records page: the receipts in a table at the desk, each row with its acts; cards on a phone
    return MasterListPage(
      title: l10n.counterSaleReceiptsTitle,
      actions: [HelpDot(l10n.counterSaleReceiptsTitle, anchor: MoneyHelpAnchor.moneyTillReceipts)],
      table: workspaceId == null
          ? const LoadingView()
          : AsyncReadBody<CounterBook>(
              value: ref.watch(counterBookProvider(workspaceId)),
              onRetry: () => ref.invalidate(counterBookProvider(workspaceId)),
              // an empty book still says when the paid sales could not be read: the table has the words for nothing at all
              isEmpty: (_) => false,
              data: (book) => _Book(workspaceId: workspaceId, book: book),
            ),
    );
  }
}

class _Book extends ConsumerWidget {
  const _Book({required this.workspaceId, required this.book});

  final String workspaceId;
  final CounterBook book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn;
    // a paid sale stands on top whatever the book holds of it; until the list is read the drafts stand as they are waiting
    final read = ref.watch(counterHangingProvider(workspaceId)).settledRead;
    final hanging = {for (final h in read.value ?? const <HangingSale>[]) h.id: h}; // empty-ok: unread is said above the table
    // then the sales waiting for a card answer, then the issued ones, the newest first (#4873): the order a cashier
    // looks for the sale just made in
    final issued = [...book.issued]
      ..sort((a, b) => (b.finalizedAt ?? DateTime(0)).compareTo(a.finalizedAt ?? DateTime(0)));
    final rows = [
      for (final h in hanging.values) h.receipt,
      for (final r in book.waiting) if (!hanging.containsKey(r.id)) r,
      ...issued,
    ];
    String title(CounterBookReceipt r) => _title(l10n, book, r, money(r.currency));
    Widget acts(CounterBookReceipt r) => CounterReceiptActs(workspaceId: workspaceId, book: book, receipt: r, hanging: hanging[r.id]);
    final table = RecordsTable<CounterBookReceipt>(
      key: const ValueKey('counter-receipts'),
      tableId: 'till-receipts',
      rows: rows,
      keyOf: (r) => r.id,
      searchText: (r) => [title(r), r.reason, for (final l in r.lines) l.label].join(' '),
      // a receipt issued opens as its frozen document; a draft has none yet
      onOpen: (r) {
        if (r.finalized) unawaited(showCounterReceiptSheet(context, workspaceId: workspaceId, receiptId: r.id));
      },
      empty: Text(l10n.counterSaleReceiptsEmpty, textAlign: TextAlign.center),
      columns: [
        RecordColumn(
          id: 'receipt',
          label: l10n.counterSaleShareTitle,
          rank: 0,
          flex: 2,
          cell: (context, r) => _Heading(workspaceId: workspaceId, book: book, receipt: r, title: title(r), hanging: hanging[r.id]),
        ),
        RecordColumn(
          id: 'lines',
          label: l10n.standaloneInvoiceLines,
          rank: 2,
          flex: 3,
          cell: (context, r) => _Lines(book: book, receipt: r),
        ),
        RecordColumn(
          id: 'total',
          label: l10n.invoiceRegisterTotal,
          kind: RecordColumnKind.number,
          rank: 0,
          flex: 2,
          cell: (context, r) => Text(_totals(l10n, r, money(r.currency))),
          sortKey: (r) => r.direction * r.totalMinor,
        ),
        RecordColumn(
          id: 'payment',
          label: l10n.invoicePageMorePayment,
          rank: 1,
          flex: 2,
          cell: (context, r) => _Payment(receipt: r),
        ),
        RecordColumn(id: 'acts', label: l10n.myReservationsColumnActions, rank: 0, flex: 3, cell: (context, r) => acts(r)),
      ],
      cardBuilder: (context, r) => KitCard(
        key: ValueKey('counter-receipt-${r.id}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Heading(workspaceId: workspaceId, book: book, receipt: r, title: title(r), hanging: hanging[r.id], keyed: false),
            Text(_totals(l10n, r, money(r.currency))),
            const SizedBox(height: AppSpacing.sm),
            _Lines(book: book, receipt: r),
            _Payment(receipt: r),
            const SizedBox(height: AppSpacing.sm),
            acts(r),
          ],
        ),
      ),
    );
    // #4414 kept: the receipts stay readable, and the words name the list that is missing
    if (!read.hasError) return table;
    return Column(
      children: [
        InlineBanner(
          key: const ValueKey('counter-hanging-unread'),
          icon: Icons.sync_problem_outlined,
          text: l10n.counterHangingUnread,
          actionLabel: l10n.commonRetry,
          onAction: () => ref.invalidate(counterHangingProvider(workspaceId)),
        ),
        Expanded(child: table),
      ],
    );
  }
}

String _title(AppLocalizations l10n, CounterBook book, CounterBookReceipt r, MoneyFormat money) {
  if (!r.finalized) return l10n.counterSaleDraft(money.formatMinor(r.totalMinor));
  if (r.isCorrection) return l10n.counterSaleCorrection(r.number, book.byId(r.correctsId ?? '')?.number ?? '');
  if (r.isPayment) {
    final original = r.correctsId;
    return original == null ? l10n.counterPaymentListed(r.number) : l10n.counterPaymentListedBack(r.number, book.byId(original)?.number ?? '');
  }
  return l10n.counterSaleSale(r.number);
}

/// The total and the tax of a receipt; a payment of an invoice has no tax of its own, and one given back is below zero.
String _totals(AppLocalizations l10n, CounterBookReceipt r, MoneyFormat money) => r.isPayment
    ? l10n.counterSaleTotal(money.formatMinor(r.direction * r.totalMinor))
    : '${l10n.counterSaleTotal(money.formatMinor(r.totalMinor))} · ${l10n.counterSaleTax(money.formatMinor(r.taxMinor))}';

String _tenderState(AppLocalizations l10n, CounterBookTender t) {
  if (t.needsReconciliation) return l10n.counterSaleStateReconcile;
  return switch (t.tenderState) {
    TenderState.requested => l10n.counterSaleStateRequested,
    TenderState.unknown => l10n.counterSaleStateUnknown,
    TenderState.refused => l10n.counterSaleStateRefused,
    TenderState.recorded || TenderState.accepted => l10n.invoiceSendStatusAccepted,
  };
}

String _tenderKind(AppLocalizations l10n, CounterBookTender t) => switch (t.tenderKind) {
  TenderKind.cash => l10n.counterSaleTenderCash,
  TenderKind.card => l10n.paymentMethodCard,
  TenderKind.mealVoucher => l10n.counterSaleTenderMealVoucher,
  TenderKind.other => l10n.counterSaleTenderOther,
  TenderKind.unknown => t.kind,
};

/// A receipt's name, when and on which till it was issued, why it was corrected, and whether it waits for a card
/// answer. [keyed]: the row's own key on the name, at the desk; a phone's card carries it.
class _Heading extends ConsumerWidget {
  const _Heading({required this.workspaceId, required this.book, required this.receipt, required this.title, this.hanging, this.keyed = true});

  final String workspaceId;
  final CounterBook book;
  final CounterBookReceipt receipt;
  final String title;

  /// Set for a sale the card paid that has no receipt.
  final HangingSale? hanging;
  final bool keyed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final r = receipt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, key: keyed ? ValueKey('counter-receipt-${r.id}') : null, style: theme.textTheme.titleSmall),
        // #4873 -- when and on which till it was issued
        if (_issuedOn(context, ref, workspaceId, r) case final issuedOn?)
          Text(key: ValueKey('counter-receipt-when-${r.id}'), issuedOn, style: theme.textTheme.bodySmall),
        if (r.reason.isNotEmpty) Text(l10n.tillDaySessionReason(r.reason)),
        if (hanging case final paid?)
          StatusChip(
            key: ValueKey('counter-receipt-hanging-${r.id}'),
            label: paid.ended ? l10n.counterHangingEnded : l10n.counterHangingTitle,
            tone: StatusTone.warn,
            whole: true,
          )
        else if (book.waiting.any((w) => w.id == r.id))
          StatusChip(key: ValueKey('counter-receipt-waiting-${r.id}'), label: l10n.counterSaleWaitingTitle, tone: StatusTone.warn, whole: true),
      ],
    );
  }
}

/// A receipt's lines, and what is left of each line of a sale once corrected.
class _Lines extends StatelessWidget {
  const _Lines({required this.book, required this.receipt});

  final CounterBook book;
  final CounterBookReceipt receipt;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final money = format.moneyIn(receipt.currency);
    final small = Theme.of(context).textTheme.bodySmall;
    final r = receipt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in r.lines) ...[
          Text('${quantityTextInUnit(l10n, format, line.quantity, line.unit)} ${line.label} · ${money.formatMinor(line.grossMinor)}'),
          if (r.isSale && r.finalized && book.leftOf(line) != line.quantity)
            Text(l10n.counterSaleLeft(quantityTextInUnit(l10n, format, book.leftOf(line), line.unit)), style: small),
        ],
      ],
    );
  }
}

/// How a receipt was paid, each tender with its state, and what a correction gave back.
class _Payment extends StatelessWidget {
  const _Payment({required this.receipt});

  final CounterBookReceipt receipt;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(receipt.currency);
    final small = Theme.of(context).textTheme.bodySmall;
    final r = receipt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final t in r.tenders) ...[
          Text(l10n.counterSaleTenderLine(_tenderKind(l10n, t), money.formatMinor(r.direction * t.amountMinor), _tenderState(l10n, t))),
          if (t.tenderKind == TenderKind.card && t.providerKey.isNotEmpty) Text(l10n.counterSaleReference(t.providerKey), style: small),
        ],
        if (r.isCorrection) Text(l10n.counterSaleRefunded(money.formatMinor(r.refundedMinor), money.formatMinor(r.totalMinor))),
      ],
    );
  }
}

/// #4873 -- the date and time [r] was issued and the till it was issued on, as one line; null before it was issued.
String? _issuedOn(BuildContext context, WidgetRef ref, String workspaceId, CounterBookReceipt r) {
  final at = r.finalizedAt;
  if (at == null) return null;
  final tills = ref.watch(tillDrawerProvider(workspaceId)).value ?? const <DrawerTill>[]; // empty-ok: the till is named when the tills are read
  final till = tills.where((t) => t.id == r.tillId).firstOrNull?.name;
  final when = appFormatOf(context).dateTime(at);
  return till == null ? when : '$when · $till';
}
