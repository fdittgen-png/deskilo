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
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/page_more_menu.dart';
import '../../../../core/ui/kit/record_actions.dart';
import '../../../../core/ui/kit/record_pane_bar.dart';
import '../../application/customer_quote_commands.dart';
import '../../domain/business_link.dart';
import '../../domain/customer_order.dart' show OrderRefusal;
import '../../domain/customer_quote.dart';
import '../../domain/order_next_step.dart';
import '../../providers/all_at_once_providers.dart';
import '../../providers/customer_order_providers.dart';
import '../../providers/customer_quote_providers.dart';
import '../../providers/goods_delivery_providers.dart';
import '../../providers/sales_list_providers.dart';
import '../orders/all_at_once_sheet.dart';
import '../orders/order_text.dart';
import '../quotes/quote_conversion_sheet.dart';
import '../quotes/quote_decision_sheet.dart';
import '../quotes/quote_deposit_sheet.dart';
import '../quotes/quote_page_content.dart';
import '../quotes/quote_send_question.dart';
import '../quotes/quote_set_aside_sheet.dart';
import '../quotes/quote_text.dart';
import '../standalone/line_asks.dart';
import '../widgets/linked_business_write.dart';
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

  /// The page's own scrolling and its deliveries, for the way from a refusal to them.
  final _scroll = ScrollController();
  final _deliveries = GlobalKey();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Brings the deliveries of the quote into view. The list builds its cards only near the window, so it goes on a window at
  /// a time until they are there.
  Future<void> _showDeliveries() async {
    while (mounted && _deliveries.currentContext == null && _scroll.hasClients) {
      final at = _scroll.position;
      if (at.pixels >= at.maxScrollExtent) return;
      _scroll.jumpTo((at.pixels + at.viewportDimension).clamp(0, at.maxScrollExtent));
      await WidgetsBinding.instance.endOfFrame;
    }
    final section = _deliveries.currentContext;
    if (section != null && section.mounted) await Scrollable.ensureVisible(section);
  }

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

  /// Runs [act], reads the quote again and says a refusal; once it is done the page [goTo] opens, when one is named.
  Future<void> _run(
    String workspaceId,
    Future<CommandOutcome<Object?>> Function(CustomerQuoteCommands) act, {
    String? goTo,
  }) async {
    _start();
    final outcome = await act(ref.read(customerQuoteCommandProvider));
    if (!mounted) return;
    ref
      ..invalidate(customerQuotePagesProvider)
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
    if (goTo != null && outcome is CommandDone) context.go(goTo);
  }

  /// #4623 SO2 -- the order of the accepted quote: made, or the one it has; then opened.
  Future<void> _makeOrder(String workspaceId, CustomerQuote quote) async {
    _start();
    final outcome = await ref.read(customerOrderCommandProvider).fromQuote(workspaceId, quote.id);
    if (!mounted) return;
    ref
      ..invalidate(customerQuotePagesProvider)
      ..invalidate(customerQuoteProvider((workspaceId: workspaceId, quoteId: widget.quoteId)))
      ..invalidate(customerOrderPagesProvider);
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

  /// The one press for order, delivery and invoice; then the order it made is opened, however far it came.
  Future<void> _allAtOnce(String workspaceId, CustomerQuote quote, AllAtOnceOffer offer) async {
    final answer = await showAllAtOnce(
      context,
      terms: (workspaceId: workspaceId, profileId: quote.current?.paymentTermProfileId, memberId: quote.subjectId),
      offer: offer,
      quoteId: quote.id,
    );
    // where no order was made the sheet has said why, and the page stands as it was
    if (answer?.orderId case final id? when mounted) context.go(Routes.moneyOrder(id));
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
        ? await QuoteConversion.show(
            context,
            workspaceId: workspaceId,
            quote: quote,
            deliveries: MoneyViewData.gates(ref).goodsDeliveryOn
                ? ref
                      .read(goodsDeliveriesProvider((
                        workspaceId: workspaceId,
                        source: GoodsDeliverySource.quote,
                        sourceId: quote.id,
                      )))
                      .value
                : null,
          )
        : await QuoteDecisionSheet.show(context, workspaceId: workspaceId, quote: quote);
    if (!done || !mounted) return;
    ref
      ..invalidate(customerQuotePagesProvider)
      ..invalidate(customerQuoteProvider((workspaceId: workspaceId, quoteId: widget.quoteId)));
  }

  /// The corrections of the quote, behind More: a first draft is discarded,
  /// a sent quote is amended (another revision, opened in the editor) or cancelled, an accepted one is set aside.
  /// Nothing, not even the heading, when there is nothing to correct.
  List<PageMoreEntry> _corrections(String workspaceId, CustomerQuote quote) {
    final l10n = context.l10n;
    final draft = quote.draft;
    final entries = [
      if (draft != null && quote.status == QuoteStatus.draft)
        PageMoreEntry(
          key: const ValueKey('quote-discard'),
          label: l10n.quoteDiscardDraft,
          onSelected: () => unawaited(
            _run(workspaceId, (c) => c.discardDraft(workspaceId, quote.id), goTo: Routes.moneyQuotes),
          ),
        ),
      if (draft == null && quote.status == QuoteStatus.sent) ...[
        PageMoreEntry(
          key: const ValueKey('quote-amend'),
          label: l10n.quoteAmend,
          onSelected: () => unawaited(
            _run(workspaceId, (c) => c.amend(workspaceId, quote.id), goTo: Routes.moneyQuoteEdit(quote.id)),
          ),
        ),
        PageMoreEntry(
          key: const ValueKey('quote-cancel'),
          label: l10n.quoteCancelAction,
          onSelected: () => unawaited(_run(workspaceId, (c) => c.cancel(workspaceId, quote.id))),
        ),
      ],
      if (quote.canBeSetAside)
        PageMoreEntry(
          key: const ValueKey('quote-set-aside'),
          label: l10n.quoteSetAsideAction,
          onSelected: () => unawaited(showQuoteSetAside(
            context,
            workspaceId: workspaceId,
            quoteId: quote.id,
            showDeliveries: () => unawaited(_showDeliveries()),
          )),
        ),
    ];
    if (entries.isEmpty) return entries;
    return [
      PageMoreEntry.heading(
        key: const ValueKey('quote-more-corrections'),
        label: l10n.invoicePageMoreCorrections,
      ),
      ...entries,
    ];
  }

  /// Sends [draft] as last saved, once its lines were read. The server would refuse an unfinished one, so nothing is
  /// asked and nothing is sent: the page says what is missing.
  Future<void> _send(String workspaceId, CustomerQuote quote, QuoteRevision draft) async {
    if (draft.missing.isNotEmpty) return setState(() => _sayMissing(draft.missing));
    if (!await askQuoteSend(context, draft)) return;
    await _run(
      workspaceId,
      (c) => c.send(workspaceId, quote.id, revision: draft.revision, version: draft.draftVersion),
    );
  }

  /// What the issuer does now, the main action last and the other one beside it, as [quoteSteps] says.
  List<RecordPageAction> _actions(String workspaceId, CustomerQuote quote) {
    final l10n = context.l10n;
    final gates = MoneyViewData.gates(ref);
    final atOnce = quoteAtOnce(ref, workspaceId, quote, deliveriesOn: gates.goodsDeliveryOn);
    final steps = quoteSteps(quote, ordersOn: gates.salesOrdersOn, allAtOnce: atOnce.takesPlace);
    RecordPageAction act(SalesStep step, String key, VoidCallback onPressed, {bool writes = true}) => RecordPageAction(
      key: ValueKey(key),
      label: quoteStepLabel(l10n, quote, step),
      beside: true,
      // nothing is pressed while a button may still come or go beside it
      onPressed: (_busy || atOnce.reading) && writes ? null : onPressed,
    );
    return [
      for (final step in steps.reversed)
        switch (step) {
          SalesStep.edit => act(step, 'quote-edit', () => context.go(Routes.moneyQuoteEdit(quote.id))),
          SalesStep.send => act(step, 'quote-send', () => unawaited(_send(workspaceId, quote, quote.draft!))),
          SalesStep.recordAnswer => act(
            step,
            'quote-record-answer',
            () => unawaited(_answer(context, workspaceId, quote, convert: false)),
          ),
          SalesStep.allAtOnce => act(
            step,
            'quote-all-at-once',
            () => unawaited(_allAtOnce(workspaceId, quote, atOnce.offer!)),
          ),
          SalesStep.createOrder => act(step, 'quote-make-order', () => unawaited(_makeOrder(workspaceId, quote))),
          SalesStep.openOrder => act(
            step,
            'quote-open-order',
            () => context.go(Routes.moneyOrder(quote.order!.id)),
            writes: false,
          ),
          SalesStep.openInvoice => act(
            step,
            'quote-open-invoice',
            () => context.go(Routes.invoice(quote.invoiceId!)),
            writes: false,
          ),
          _ => act(step, 'quote-convert', () => unawaited(_answer(context, workspaceId, quote, convert: true))),
        },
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
    final more = [
      if (acts) ...[
        ...recordMoreEntries(context, actions),
        ...quoteDepositEntries(context, ref, id, quote),
        ..._corrections(id, quote),
      ],
      if (id != null && quote != null)
        ...linkedWriteEntries(context, ref, (
          workspaceId: id,
          kind: NewLinkedRecordKind.customer,
          recordId: quote.subjectId,
        ), title),
    ];
    final barActions = [
      ...recordBarActions(context, actions),
      if (more.isNotEmpty)
        PageMoreMenu(
          key: const ValueKey('quote-more'),
          enabled: !_busy,
          entries: more,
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
            data: (quote) => QuotePageContent(
              quote: quote,
              workspaceId: id,
              canIssue: canIssue,
              said: _said,
              missing: _missing,
              asksForPart: _asksForPart,
              scroll: _scroll,
              deliveriesKey: _deliveries,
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
