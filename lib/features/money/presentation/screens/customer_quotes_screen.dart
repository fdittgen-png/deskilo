// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 (cut 2) -- the quotes of the business on a screen of their own
// (`/money/quotes`): what was offered to a billing customer, and where each
// offer stands. A list that could not be read says so: it is never shown as "no
// quotes". The issuer's right to issue invoices opens the New quote door.
// #4492 -- the list is a records table like the invoices beside it: number,
// customer, state, validity and amount as columns (cards on a phone), a
// filter, the states as chips and the total per currency.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/storage/pane_width_store.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/kit/list_detail_scaffold.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/record_card_parts.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../domain/customer_quote.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/sales_list_providers.dart';
import '../quotes/quote_text.dart';
import 'customer_quote_screen.dart';
import 'money_view_data.dart';
import 'sales_list_served.dart';

class CustomerQuotesScreen extends ConsumerWidget {
  const CustomerQuotesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final gates = MoneyViewData.gates(ref);
    final workspace = gates.workspace;
    final canIssue = MoneyViewData.purchasePermissionNames(ref).contains('issueInvoices');
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.quotesTitle,
        actions: [
          if (workspace != null && gates.canRentOut)
            IconButton(
              key: const ValueKey('quotes-rental'),
              tooltip: l10n.spaceRentalRentOut,
              icon: const Icon(Icons.key_outlined),
              onPressed: () => context.push('${Routes.spaceRental}?mode=rent'),
            ),
          if (canIssue && workspace != null)
            pageBarAction(
              key: const ValueKey('quote-new'),
              label: l10n.quotesNew,
              onPressed: () => context.go(Routes.moneyQuoteNew),
            ),
          HelpDot(l10n.quotesTitle, anchor: MoneyHelpAnchor.moneyQuotes),
        ],
      ),
      // #4795 -- a quote opens at its address: beside the table on a large window, a page of its own below it
      body: workspace == null
          ? const SizedBox.shrink()
          : OpenRecord(
              listPath: Routes.moneyQuotes,
              builder: (context, id) => ListDetailScaffold(
                id: 'customer-quotes',
                paneStore: ref.watch(paneWidthStoreProvider),
                list: _Body(workspaceId: workspace.id),
                selected: recordBesideList(context) ? id : null,
                onClose: () => closeRecord(context, Routes.moneyQuotes),
                onMove: (id) => moveToRecord(context, Routes.moneyQuotes, id),
                detail: (context, id) => CustomerQuoteScreen(
                  key: ValueKey('quote-record-$id'),
                  quoteId: id,
                  onClose: () => closeRecord(context, Routes.moneyQuotes),
                ),
              ),
            ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final SalesListKey list = (workspaceId: workspaceId, customer: null);
    final pages = customerQuotePagesProvider(list);
    final quotes = ref.watch(pages);
    // empty-ok: the names only label the rows; without them a row names no customer
    final names = quoteCustomerNames(
      ref.watch(billingCustomersProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value ?? const [], // empty-ok: the names only label the rows
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          // A sentence keeps a line a person reads, also above a wide table.
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: MasterListMetrics.introMaxWidth),
              child: Text(l10n.quotesIntro, style: Theme.of(context).textTheme.bodyMedium),
            ),
          ),
        ),
        Expanded(
          child: switch (quotes) {
            // A typed refusal keeps its own words (#4414), which the table's
            // plain failure does not carry.
            AsyncError(:final error) => Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: ReadFailureBanner(
                error: error,
                refusal: error is QuoteRefusal
                    ? quoteRefusalText(l10n, error)
                    : null,
                retryKey: const ValueKey('quotes-retry'),
                onRetry: () => ref.invalidate(pages),
              ),
            ),
            _ => _QuotesTable(
              shown: quotes.value,
              query: ref.watch(quoteListAskingProvider(list).select((asked) => asked.table)),
              served: servedList(
                quotes,
                onQuery: ref.read(quoteListAskingProvider(list).notifier).table,
                onMore: () => unawaited(ref.read(pages.notifier).showMore()),
              ),
              names: names,
              namesOnly: ref.watch(recordingPrivacyProvider),
            ),
          },
        ),
      ],
    );
  }
}

class _QuotesTable extends StatelessWidget {
  const _QuotesTable({
    required this.shown,
    required this.query,
    required this.served,
    required this.names,
    required this.namesOnly,
  });

  /// The quotes read so far; null while the first ones are.
  final SalesListShown<CustomerQuoteRow>? shown;

  /// What is asked of the list now: the table opens with it.
  final RecordsQuery query;

  /// What the server says of the quotes beside the rows, and how it is asked for others.
  final RecordsServed served;

  /// Whether nobody is named but by [names]: invented names are shown.
  final bool namesOnly;

  /// The customers' names by subject.
  final Map<String, String> names;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    String customer(CustomerQuoteRow q) => names[q.subjectId] ?? (namesOnly ? '' : q.customerName);
    String until(CustomerQuoteRow q) => switch (q.validUntil) {
      final day? => quoteDate(context, day),
      null => '',
    };
    String amount(CustomerQuoteRow q) => quoteRowAmount(context, q);
    RecordChip<CustomerQuoteRow> chip(String id, String label) => RecordChip(id: id, label: label, keeps: (_) => true);
    return RecordsTable<CustomerQuoteRow>(
      tableId: 'customer-quotes',
      rows: shown?.rows ?? const [], // empty-ok: the table shows loading while none is read
      state: shown == null ? RecordsState.loading : RecordsState.ready,
      initialQuery: query,
      served: served,
      keyOf: (q) => q.id,
      searchText: (q) => '${q.reference ?? ''} ${customer(q)}',
      onOpen: (q) => openRecord(context, Routes.moneyQuotes, q.id),
      empty: EmptyState(
        key: const ValueKey('quotes-empty'),
        icon: Icons.request_quote_outlined,
        title: l10n.quotesEmpty,
      ),
      chips: [
        chip(QuoteStatus.draft.name, l10n.invoicingStatusDraft),
        chip(QuoteStatus.sent.name, l10n.quoteStatusSent),
        chip(QuoteStatus.accepted.name, l10n.quoteStatusAccepted),
      ],
      amountOf: (q) => switch (q.totals) {
        final totals? => (currency: totals.currency, minor: totals.totalCents),
        null => null,
      },
      amountColumn: 'total',
      formatAmount: (currency, minor) => quoteAmount(
        context,
        QuoteTotals(totalCents: minor, currency: currency),
      ),
      columns: [
        RecordColumn(
          id: 'number',
          label: l10n.invoiceRegisterNumber,
          kind: RecordColumnKind.documentNumber,
          flex: 2,
          hideable: false,
          sortKey: sortedByServer,
          cell: (_, q) => Text(q.reference ?? ''),
        ),
        RecordColumn(
          id: 'customer',
          label: l10n.invoicingColCustomer,
          rank: 0,
          flex: 4,
          sortKey: sortedByServer,
          cell: (_, q) => Text(customer(q), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'state',
          label: l10n.invoicingColStatus,
          kind: RecordColumnKind.state,
          rank: 0,
          flex: 3,
          sortKey: sortedByServer,
          cell: (_, q) => Align(
            alignment: AlignmentDirectional.centerStart,
            child: quoteRowChip(l10n, q),
          ),
        ),
        RecordColumn(
          id: 'valid-until',
          label: l10n.quoteFieldValidUntil,
          kind: RecordColumnKind.date,
          rank: 1,
          staysBeside: false,
          flex: 3,
          sortKey: sortedByServer,
          cell: (_, q) => Text(until(q)),
        ),
        RecordColumn(
          id: 'total',
          label: l10n.invoiceRegisterTotal,
          kind: RecordColumnKind.number,
          rank: 0,
          flex: 3,
          sortKey: sortedByServer,
          cell: (_, q) => Text(amount(q)),
        ),
      ],
      cardBuilder: (context, q) {
        // Its number and its customer name the card (#4996: a draft has its number too). The state
        // is said once, in its chip under the amount, as the row says it.
        final head = [
          if (q.reference case final number?) CardPart.figure(number),
          if (customer(q).isNotEmpty) CardPart.words(customer(q)),
        ];
        return ListTile(
          key: ValueKey('quote-row-${q.id}'),
          title: RecordCardLine(head.isEmpty ? [CardPart.words(l10n.reportDocQuote)] : head),
          subtitle: until(q).isEmpty ? null : RecordCardLine([CardPart.figure(l10n.quoteValidUntil(until(q)))]),
          trailing: RecordCardEnd(
            children: [
              if (amount(q).isNotEmpty) Text(amount(q)),
              quoteRowChip(l10n, q),
            ],
          ),
        );
      },
    );
  }
}
