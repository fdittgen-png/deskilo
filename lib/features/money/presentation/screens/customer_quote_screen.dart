// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 (cut 2) -- one quote (`/money/quotes/:id`): the revision on offer, its
// history and what the issuer may do now. A sent revision is shown as it was
// frozen (its amounts are the real issuer's); a draft shows none, they are
// worked out when it is sent. Every action is the server's decision: a refusal
// or a lost answer is said, and the quote is read again.
// #4492 -- the page has the invoice page's anatomy: its name in the bar, the
// state said once in the summary card, the sections as cards, the action of
// the moment in the bottom bar (Send, Record the answer, Invoice this quote)
// and the corrections (amend, cancel, discard) behind the worded More.
// #4623 SO2 -- with the sales orders on, an accepted quote becomes an order
// (Create the order); a quote with an order that stands opens it, and is
// invoiced from it, never beside it.
// #4795 -- the quote is a record at its address: beside the quotes table on a
// large window, a page of its own below it. The action of the moment is the
// bar's worded main action at the desk, the bottom bar's only on a phone.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/page_more_menu.dart';
import '../../../../core/ui/kit/record_actions.dart';
import '../../../../core/ui/kit/record_pane_bar.dart';
import '../../../../core/ui/open_modal.dart';
import '../../application/customer_quote_commands.dart';
import '../../domain/customer_order.dart' show OrderRefusal;
import '../../domain/customer_quote.dart';
import '../../domain/delivery_destination.dart';
import '../../domain/goods_delivery.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/customer_order_providers.dart';
import '../../providers/customer_quote_providers.dart';
import '../goods_delivery_section.dart';
import '../orders/order_text.dart';
import '../quote_print.dart';
import '../quotes/quote_conversion_sheet.dart';
import '../quotes/quote_decision_sheet.dart';
import '../quotes/quote_page_parts.dart';
import '../quotes/quote_text.dart';
import '../sent_invoice.dart';
import '../standalone/line_asks.dart';
import '../widgets/seller_facts_way.dart';
import 'money_view_data.dart';

class CustomerQuoteScreen extends ConsumerStatefulWidget {
  const CustomerQuoteScreen({super.key, required this.quoteId, this.onClose});

  final String quoteId;

  /// Set when the quote stands beside the quotes table: its close.
  final VoidCallback? onClose;

  @override
  ConsumerState<CustomerQuoteScreen> createState() => _CustomerQuoteScreenState();
}

class _CustomerQuoteScreenState extends ConsumerState<CustomerQuoteScreen> {
  bool _busy = false;
  String? _said;

  /// The facts the last refusal named; the business's own can be entered from here.
  List<String> _missing = const [];

  /// Whether [_said] names a part of a line to be filled in, so that the editor opens at its field from here.
  bool _asksForPart = false;

  /// What the page says of a quote that was not sent because [missing] is left out: the first part and its line, or the
  /// facts themselves where no part of a line is among them.
  void _sayMissing(List<String> missing) {
    final l10n = context.l10n;
    final part = missingSaid(l10n, missing, l10n.quoteNotSentMissing);
    _asksForPart = part != null;
    _said = part ?? quoteRefusalText(l10n, QuoteRefusal(QuoteRefusalKind.incomplete, missing: missing));
    _missing = missing;
  }

  /// Rests the actions while one is on its way, and takes back what the last one answered.
  void _start() => setState(() {
    _busy = true;
    _said = null;
    _missing = const [];
    _asksForPart = false;
  });

  Future<void> _run(
    String workspaceId,
    Future<CommandOutcome<Object?>> Function(CustomerQuoteCommands) act, {
    bool leave = false,
  }) async {
    _start();
    final outcome = await act(ref.read(customerQuoteCommandProvider));
    if (!mounted) return;
    ref
      ..invalidate(customerQuotesProvider(workspaceId))
      ..invalidate(customerQuoteProvider((workspaceId: workspaceId, quoteId: widget.quoteId)));
    final l10n = context.l10n;
    setState(() {
      _busy = false;
      _said = switch (outcome) {
        CommandDone() => null,
        CommandRefused(refusal: Refusal(cause: final QuoteRefusal refusal)) =>
          quoteRefusalText(l10n, refusal, format: appFormatOf(context)),
        _ => l10n.quoteUnreached,
      };
      _missing = switch (outcome) {
        CommandRefused(refusal: Refusal(cause: final QuoteRefusal refusal)) => quoteMissingFacts(refusal),
        _ => const [],
      };
      if (_missing.isNotEmpty) _sayMissing(_missing);
    });
    if (leave && outcome is CommandDone) context.go(Routes.moneyQuotes);
  }

  /// #4623 SO2 -- the order of the accepted quote: made, or the one it has; then opened.
  Future<void> _makeOrder(String workspaceId, CustomerQuote quote) async {
    _start();
    final outcome = await ref.read(customerOrderCommandProvider).fromQuote(workspaceId, quote.id);
    if (!mounted) return;
    ref
      ..invalidate(customerQuotesProvider(workspaceId))
      ..invalidate(customerQuoteProvider((workspaceId: workspaceId, quoteId: widget.quoteId)))
      ..invalidate(customerOrdersProvider(workspaceId));
    final l10n = context.l10n;
    setState(() {
      _busy = false;
      _said = switch (outcome) {
        CommandDone() => null,
        CommandRefused(refusal: Refusal(cause: final OrderRefusal refusal)) => orderRefusalText(l10n, refusal),
        _ => l10n.orderUnreached,
      };
    });
    if (outcome case CommandDone(value: final made)) context.go(Routes.moneyOrder(made.orderId));
  }

  /// The answer sheet, or the conversion sheet; the quote is read again after
  /// either closes with something done.
  Future<void> _answer(
    BuildContext context,
    String workspaceId,
    CustomerQuote quote, {
    required bool convert,
  }) async {
    final done = convert
        ? await QuoteConversion.show(context, workspaceId: workspaceId, quote: quote)
        : await QuoteDecisionSheet.show(context, workspaceId: workspaceId, quote: quote);
    if (!done || !mounted) return;
    ref
      ..invalidate(customerQuotesProvider(workspaceId))
      ..invalidate(customerQuoteProvider((workspaceId: workspaceId, quoteId: widget.quoteId)));
  }

  /// The corrections of the quote, behind More: a first draft is discarded,
  /// a sent quote is amended (another revision) or cancelled.
  List<PageMoreEntry> _corrections(String workspaceId, CustomerQuote quote) {
    final l10n = context.l10n;
    final draft = quote.draft;
    return [
      PageMoreEntry.heading(
        key: const ValueKey('quote-more-corrections'),
        label: l10n.invoicePageMoreCorrections,
      ),
      if (draft != null && quote.status == QuoteStatus.draft)
        PageMoreEntry(
          key: const ValueKey('quote-discard'),
          label: l10n.quoteDiscardDraft,
          onSelected: () => unawaited(
            _run(workspaceId, (c) => c.discardDraft(workspaceId, quote.id), leave: true),
          ),
        ),
      if (draft == null && quote.status == QuoteStatus.sent) ...[
        PageMoreEntry(
          key: const ValueKey('quote-amend'),
          label: l10n.quoteAmend,
          onSelected: () => unawaited(_run(workspaceId, (c) => c.amend(workspaceId, quote.id))),
        ),
        PageMoreEntry(
          key: const ValueKey('quote-cancel'),
          label: l10n.quoteCancelAction,
          onSelected: () => unawaited(_run(workspaceId, (c) => c.cancel(workspaceId, quote.id))),
        ),
      ],
    ];
  }

  /// #4817 -- whether the person sends [draft] as last saved, having read the lines that go out.
  Future<bool> _confirmSend(QuoteRevision draft) async {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final currency = draft.totals?.currency ?? format.currencyCode;
    final yes = await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        key: const ValueKey('quote-send-question'),
        scrollable: true,
        title: Text(l10n.quoteSendSavedTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.quoteSendSavedBody),
            for (final line in draft.lines)
              Text(l10n.quoteLineWithDetail(line.description, quoteLineText(l10n, format, line, currency))),
          ],
        ),
        actions: [
          TextButton(
            key: const ValueKey('quote-send-cancel'),
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('quote-send-confirm'),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(l10n.quoteSend),
          ),
        ],
      ),
    );
    return yes ?? false;
  }

  /// What the issuer does now, the main action last: a draft is edited and
  /// sent, a sent quote gets its answer, an accepted one becomes an order or
  /// is invoiced, one with an order opens it, an invoiced one opens its invoice.
  List<RecordPageAction> _actions(String workspaceId, CustomerQuote quote) {
    final l10n = context.l10n;
    final draft = quote.draft;
    final ordersOn = MoneyViewData.gates(ref).salesOrdersOn;
    final waiting = quote.status == QuoteStatus.accepted && quote.invoiceId == null;
    RecordPageAction act(String key, String label, VoidCallback onPressed) =>
        RecordPageAction(key: ValueKey(key), label: label, onPressed: _busy ? null : onPressed);
    return [
      if (draft != null) ...[
        act('quote-edit', l10n.quoteEditDraft, () => context.go(Routes.moneyQuoteEdit(quote.id))),
        act(
          'quote-send',
          l10n.quoteSend,
          () => unawaited(() async {
            // the server would refuse it: nothing is asked and nothing is sent
            if (draft.missing.isNotEmpty) return setState(() => _sayMissing(draft.missing));
            // #4817 -- the page sends the draft as last saved: it says so, with the lines that go out
            if (!await _confirmSend(draft)) return;
            await _run(
              workspaceId,
              (c) => c.send(
                workspaceId,
                quote.id,
                revision: draft.revision,
                version: draft.draftVersion,
              ),
            );
          }()),
        ),
      ],
      if (draft == null && quote.status == QuoteStatus.sent)
        act(
          'quote-record-answer',
          l10n.quoteRecordAnswer,
          () => unawaited(_answer(context, workspaceId, quote, convert: false)),
        ),
      if (waiting && !quote.invoicedFromOrder && ordersOn)
        act('quote-make-order', l10n.quoteMakeOrder, () => unawaited(_makeOrder(workspaceId, quote))),
      if (waiting && !quote.invoicedFromOrder)
        act(
          'quote-convert',
          l10n.quoteConvert,
          () => unawaited(_answer(context, workspaceId, quote, convert: true)),
        ),
      if (quote.order case final order? when !order.cancelled && quote.invoiceId == null)
        RecordPageAction(
          key: const ValueKey('quote-open-order'),
          label: l10n.quoteOpenOrder,
          onPressed: () => context.go(Routes.moneyOrder(order.id)),
        ),
      if (quote.invoiceId case final invoiceId?)
        RecordPageAction(
          key: const ValueKey('quote-open-invoice'),
          label: l10n.quoteConvertOpenInvoice,
          onPressed: () => context.go(Routes.invoice(invoiceId)),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspace = MoneyViewData.gates(ref).workspace;
    final canIssue = MoneyViewData.purchasePermissionNames(ref).contains('issueInvoices');
    final id = workspace?.id;
    final read = id == null
        ? null
        : ref.watch(customerQuoteProvider((workspaceId: id, quoteId: widget.quoteId)));
    // The bar and the actions say what was read: while the read has failed
    // they stay away, so nothing is offered on an answer of before.
    // #4414 kept: a guard on the actions, the failure is drawn by AsyncReadBody
    final quote = read == null || read.hasError ? null : read.value;
    final acts =
        id != null && quote != null && canIssue && (quote.openForActions || quote.invoiceId != null);
    final actions = acts ? _actions(id, quote) : const <RecordPageAction>[];
    // #4996 a quote is numbered when created; a server before 1160 left a draft without one.
    final title = switch (quote?.reference) {
      final reference? => l10n.quotePageTitle(reference),
      null => l10n.reportDocQuote,
    };
    // #4795 -- the action of the moment in the bar at the desk, under the quote on a phone
    final barActions = [
      ...recordBarActions(context, actions),
      if (acts)
        PageMoreMenu(
          key: const ValueKey('quote-more'),
          enabled: !_busy,
          entries: [...recordMoreEntries(context, actions), ..._corrections(id, quote)],
        ),
    ];
    return Scaffold(
      appBar: switch (widget.onClose) {
        // beside the quotes table: the quote's own header and its close
        final close? => recordPaneBar(
          context,
          title: title,
          onClose: close,
          bottom: barActions.isEmpty ? null : recordPaneActionRow(barActions),
        ),
        null => pageBar(context, title: title, actions: barActions),
      },
      bottomNavigationBar: recordBottomBar(context, actions),
      body: id == null || read == null
          ? const SizedBox.shrink()
          : AsyncReadBody(
            value: read,
            refusal: (error) => error is QuoteRefusal
                ? quoteRefusalText(l10n, error)
                : null,
            retryKey: const ValueKey('quote-retry'),
            onRetry: () => ref.invalidate(
              customerQuoteProvider((workspaceId: id, quoteId: widget.quoteId)),
            ),
            data: (quote) => _Content(
              quote: quote,
              workspaceId: id,
              canIssue: canIssue,
              said: _said,
              missing: _missing,
              asksForPart: _asksForPart,
              // entered: the refusal no longer holds, and the quote can be sent again
              onFilled: () {
                if (!mounted) return;
                setState(() {
                  _said = null;
                  _missing = const [];
                  _asksForPart = false;
                });
              },
            ),
          ),
    );
  }
}

/// The quote's sections, each a card: the summary, the lines, the revisions
/// and the document.
class _Content extends ConsumerWidget {
  const _Content({
    required this.quote,
    required this.workspaceId,
    required this.canIssue,
    required this.said,
    required this.missing,
    required this.asksForPart,
    required this.onFilled,
  });

  final CustomerQuote quote;
  final String workspaceId;
  final bool canIssue;

  /// What the last action answered when it was not done.
  final String? said;

  /// The facts [said] names, and what happens once the business's own are entered.
  final List<String> missing;
  final VoidCallback onFilled;

  /// Whether [said] names a part of a line, which the editor is then opened at.
  final bool asksForPart;

  /// Whether an accepted line offers its engagement: the feature is on, the
  /// person may issue, and the accepted revision is the one shown.
  bool _canFollow(WidgetRef ref) =>
      canIssue &&
      (quote.status == QuoteStatus.accepted || quote.status == QuoteStatus.converted) &&
      quote.decision?.revision == quote.shown?.revision &&
      MoneyViewData.gates(ref).serviceFulfilmentOn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = quoteCustomerNames(
      ref.watch(billingCustomersProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value ?? const [], // empty-ok: the name only labels the quote
    );
    final shown = quote.shown;
    return ListView(
      padding: AppSpacing.mdAll,
      children: [
        if (said case final words?)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: RefusalWithSellerFacts(
              said: words,
              saidKey: const ValueKey('quote-said'),
              missing: missing,
              onFilled: onFilled,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (asksForPart) MissingWay(address: Routes.moneyQuoteEdit(quote.id, showMissing: true), keyPrefix: 'quote'),
        QuoteSummaryCard(quote: quote, customer: names[quote.subjectId]),
        if (shown != null) ...[
          const SizedBox(height: AppSpacing.md),
          QuoteLinesCard(
            quote: quote,
            shown: shown,
            workspaceId: workspaceId,
            canFollow: _canFollow(ref),
          ),
        ],
        // #4561 — an accepted quote's goods may leave before the invoice
        if (shown != null &&
            (quote.status == QuoteStatus.accepted || quote.status == QuoteStatus.converted) &&
            quote.decision?.revision == shown.revision &&
            MoneyViewData.gates(ref).goodsDeliveryOn) ...[
          const SizedBox(height: AppSpacing.md),
          GoodsDeliverySection(
            workspaceId: workspaceId,
            source: GoodsDeliverySource.quote,
            sourceId: quote.id,
            lines: goodsLinesOfQuote(shown.lines),
            // #4623 SO4 -- a quote with an order that stands delivers through its order
            canDeliver: canIssue && quote.status == QuoteStatus.accepted && !quote.invoicedFromOrder,
            sourceNumber: quote.reference ?? '',
            customer: () => SentInvoice(context, ref)
                .customerNamed(workspaceId, quote.subjectId, names[quote.subjectId] ?? ''),
            destinations: lineDestinations(shown.header.handover, shown.lines),
            canTrack: canIssue && MoneyViewData.gates(ref).salesOrdersOn,
          ),
        ],
        if (quote.revisions.length > 1) ...[
          const SizedBox(height: AppSpacing.md),
          QuoteRevisionsCard(quote: quote),
        ],
        if (quoteDocumentRevision(quote) != null) ...[
          const SizedBox(height: AppSpacing.md),
          QuoteDocumentCard(quote: quote, workspaceId: workspaceId),
        ],
      ],
    );
  }
}
