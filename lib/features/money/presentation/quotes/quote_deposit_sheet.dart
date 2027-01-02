// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Asking a deposit on an accepted quote: a share or an amount, checked as the real issuer previews it and issued once.
// The sheet is the one that invoices a quote or an order, with the share or the amount in front of the due date.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/amount_input.dart';
import '../../../../core/format/decimal_input.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_more_menu.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/quote_deposit_commands.dart';
import '../../domain/customer_order.dart';
import '../../domain/customer_quote.dart';
import '../../domain/previewed_document.dart';
import '../../providers/credit_providers.dart' show businessChargesVatProvider;
import '../../providers/customer_order_providers.dart' show orderDepositCommandProvider;
import '../../providers/customer_quote_providers.dart';
import '../orders/order_text.dart' show orderRefusalText;
import '../screens/money_view_data.dart';
import '../standalone/invoice_from_document_sheet.dart';
import '../standalone/invoiced_goods.dart';
import 'quote_text.dart';

/// The share a deposit is asked with until the person writes another.
const _usualShare = '30';

/// Whether a deposit may be asked on [quote]: accepted, not invoiced, and none stands.
bool _quoteTakesDeposit(CustomerQuote quote) =>
    quote.status == QuoteStatus.accepted && quote.draft == null && quote.invoiceId == null && quote.deposit == null;

/// Whether a deposit may be asked from [order]: confirmed and not invoiced, with something left to ask and no deposit
/// unpaid. A server that knows no deposits of orders asks it of the quote behind the order, once.
bool _orderTakesDeposit(CustomerOrder order) {
  if (order.status != OrderStatus.confirmed || order.draft != null || order.invoice != null || !order.movesGoods) return false;
  final payment = order.payment;
  return switch (payment.deposits) {
    null => order.originQuoteId != null && order.deposit == null,
    final deposits =>
      deposits.applies && deposits.unpaid == null && (order.current?.totals?.totalCents ?? 0) > payment.prepaidMinor,
  };
}

/// What More offers on [quote] about its deposit: to ask for one, where one can be asked.
List<PageMoreEntry> quoteDepositEntries(BuildContext context, WidgetRef ref, String workspaceId, CustomerQuote quote) =>
    _quoteTakesDeposit(quote)
    ? _askEntry(context, _depositsOn(ref), 'quote', () => _showAskDepositOfQuote(context, workspaceId: workspaceId, quoteId: quote.id, subjectId: quote.subjectId))
    : const [];

/// What More offers on [order] about the deposit of its quote: to ask for one, where one can be asked.
List<PageMoreEntry> orderDepositEntries(BuildContext context, WidgetRef ref, String workspaceId, CustomerOrder order) =>
    _orderTakesDeposit(order)
    ? _askEntry(context, _orderDepositsOn(ref, order), 'order', () => showAskDepositOfOrder(context, workspaceId: workspaceId, order: order))
    : const [];

/// Whether a person who may issue invoices can ask a deposit from [order] now: it takes one, and the functions it
/// needs are on.
bool orderOffersDeposit(WidgetRef ref, CustomerOrder order) => _orderTakesDeposit(order) && _orderDepositsOn(ref, order);

/// Whether the business asks deposits on [order]: itemised invoices are enough, unless its server asks the quote.
bool _orderDepositsOn(WidgetRef ref, CustomerOrder order) =>
    order.payment.deposits == null ? _depositsOn(ref) : MoneyViewData.gates(ref).itemisedInvoicesOn;

/// Whether the business asks deposits: it writes quotes and the invoices they become. An order stays open while quotes
/// are off, so both are asked.
bool _depositsOn(WidgetRef ref) {
  final gates = MoneyViewData.gates(ref);
  return gates.customerQuotesOn && gates.itemisedInvoicesOn;
}

/// The entry that asks for a deposit; none where it is not [on]. A country without a deposit invoice is
/// told by the server when the deposit is checked.
List<PageMoreEntry> _askEntry(BuildContext context, bool on, String page, Future<bool> Function() ask) => [
  if (on)
    PageMoreEntry(
      key: ValueKey('$page-ask-deposit'),
      label: context.l10n.quoteDepositAsk,
      onSelected: () => unawaited(ask()),
    ),
];

/// Opens the sheet that asks a deposit on the quote [quoteId] of the customer [subjectId]; true when its invoice was
/// issued and opened from here.
Future<bool> _showAskDepositOfQuote(
  BuildContext context, {
  required String workspaceId,
  required String quoteId,
  required String subjectId,
}) => _showAsk(
  context,
  goods: goodsOfQuote(workspaceId: workspaceId, quoteId: quoteId, subjectId: subjectId),
  commands: quoteDepositCommandProvider,
);

/// Opens the same sheet for [order]. The money is asked of the order, also where a quote stands behind it; only a server
/// that knows no deposits of orders is asked for the quote's.
Future<bool> showAskDepositOfOrder(BuildContext context, {required String workspaceId, required CustomerOrder order}) =>
    order.payment.deposits == null
    ? _showAskDepositOfQuote(context, workspaceId: workspaceId, quoteId: order.originQuoteId!, subjectId: order.subjectId)
    : _showAsk(
        context,
        goods: goodsOfOrder(workspaceId: workspaceId, orderId: order.id, subjectId: order.subjectId),
        commands: orderDepositCommandProvider,
      );

/// The sheet over one document, the quote or the order [goods] names, whose [commands] prepare and issue its deposit.
Future<bool> _showAsk(
  BuildContext context, {
  required InvoicedGoods goods,
  required Provider<QuoteDepositCommands> commands,
}) {
  final (:workspaceId, :subjectId, isOrder: _, id: documentId) = goods.document;
  final format = appFormatOf(context);
  final chargesVat = ProviderScope.containerOf(context, listen: false).read(businessChargesVatProvider);
  final front = _DepositFront(format, chargesVat: chargesVat);
  return showInvoiceFromDocument(
    context,
    InvoiceFromDocument(
      keys: 'quote-deposit',
      documentId: documentId,
      goods: goods,
      // a deposit has no payment terms of its own: it falls due as an invoice of this customer does
      terms: (workspaceId: workspaceId, profileId: null, memberId: subjectId),
      front: front,
      serviceDated: false,
      words: (l10n) => InvoiceFromDocumentWords(
        title: l10n.quoteDepositAsk,
        intro: chargesVat ? l10n.quoteDepositIntro : l10n.quoteDepositIntroNoVat,
        agreed: l10n.quoteDepositAsked,
        differs: l10n.quoteDepositDiffers,
        unreached: l10n.quoteUnreached,
      ),
      prepare: (ref, _, dueOn) => ref
          .read(commands)
          .prepare(workspaceId, documentId, ask: front.ask!, dueOn: dueOn),
      issue: (ref, prep, requestId) => ref
          .read(commands)
          .issue(
            workspaceId,
            documentId,
            draftRevision: prep.draftRevision,
            requestId: requestId,
            reviewedDigest: prep.contextChanged ? prep.reviewDigest : null,
          ),
      look: (ref, unknown) => ref.read(commands).lookAsked(workspaceId, documentId, unknown),
      documentOf: (prep) => prep.documentOfLines(prep.lines),
      refusalText: (l10n, cause) => switch (cause) {
        final QuoteDepositRefusal refusal => _depositRefusalText(l10n, refusal, format),
        final QuoteRefusal refusal => quoteRefusalText(l10n, refusal, format: format),
        final OrderRefusal refusal => orderRefusalText(l10n, refusal, format: format),
        _ => null,
      },
      settled: (ref) => unawaited(savedTo(ref, const ['customer_quote_deposits', 'customer_quotes', 'customer_orders', 'invoices'])),
    ),
  );
}

/// Why a deposit may not be asked, in words.
String _depositRefusalText(AppLocalizations l10n, QuoteDepositRefusal refusal, AppFormat format) => switch (refusal.kind) {
  QuoteDepositRefusalKind.country => l10n.refusalQuoteDepositCountry,
  QuoteDepositRefusalKind.receivedOnly => l10n.refusalDepositReceivedOnly,
  QuoteDepositRefusalKind.share => l10n.quoteDepositShareRefused,
  QuoteDepositRefusalKind.amount => switch (refusal.belowCents) {
    final below? => l10n.quoteDepositAmountBelow(format.money(below)),
    null => l10n.quoteDepositAmountRefused,
  },
};

/// The share or the amount that is asked, as the person writes it.
class _DepositFront implements InvoiceFront {
  _DepositFront(this._format, {required this.chargesVat});

  final AppFormat _format;

  /// Whether the business charges VAT, so that the amount is said to include it.
  final bool chargesVat;
  final _share = TextEditingController(text: _usualShare);
  final _amount = TextEditingController();
  final _byShare = ValueNotifier(true);

  /// Whether the last check was refused here, so that the field says why.
  final _refused = ValueNotifier(false);

  /// What is asked now; null while the field holds nothing that can be asked.
  DepositAsk? get ask {
    if (_byShare.value) {
      final percent = parseDecimalInput(_share.text, locale: _format.locale, allowNegative: false);
      if (percent == null || percent <= 0 || percent >= 100) return null;
      // the server takes a share of at most two decimals
      return RegExp(r'[.,]\d{3}').hasMatch(_share.text) ? null : DepositShare(percent);
    }
    final cents = readAmountInput(
      _amount.text,
      locale: _format.locale,
      currency: _format.currencyCode,
      allowNegative: false,
    ).minor;
    return cents == null || cents <= 0 ? null : DepositAmount(cents);
  }

  @override
  bool complete() {
    _refused.value = ask == null;
    return !_refused.value;
  }

  @override
  void dispose() {
    _share.dispose();
    _amount.dispose();
    _byShare.dispose();
    _refused.dispose();
  }

  @override
  Widget build(BuildContext context, {required bool enabled, required VoidCallback onChanged}) {
    final l10n = context.l10n;
    void changed() {
      _refused.value = false;
      onChanged();
    }

    return ListenableBuilder(
      listenable: Listenable.merge([_byShare, _refused]),
      builder: (context, _) => Column(
        key: const ValueKey('quote-deposit-front'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // the sheet is shared with the invoice of a quote or an order: the help of the deposit stands in its own part
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _how(l10n, enabled: enabled, chosen: changed)),
              HelpDot(l10n.quoteDepositTitle, anchor: MoneyHelpAnchor.moneyQuoteDeposit),
            ],
          ),
          const FormGap(),
          if (_byShare.value)
            AppTextField(
              key: const ValueKey('quote-deposit-share'),
              controller: _share,
              label: l10n.quoteDepositShare,
              suffixText: '%',
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              enabled: enabled,
              error: _refused.value ? l10n.quoteDepositShareRefused : null,
              onChanged: (_) => changed(),
            )
          else
            AppAmountField(
              key: const ValueKey('quote-deposit-amount'),
              controller: _amount,
              label: chargesVat ? l10n.quoteDepositAmount : l10n.quoteDepositAmountNoVat,
              currency: _format.currencyCode,
              allowNegative: false,
              enabled: enabled,
              error: _refused.value ? l10n.quoteDepositAmountRefused : null,
              onChanged: (_) => changed(),
            ),
        ],
      ),
    );
  }

  /// The choice between a share of the total and an amount; [chosen] runs after each choice.
  Widget _how(AppLocalizations l10n, {required bool enabled, required VoidCallback chosen}) => AppChoiceChips<bool>(
    key: const ValueKey('quote-deposit-how'),
    choices: [
      AppChoice(
        value: true,
        label: l10n.quoteDepositByShare,
        key: const ValueKey('quote-deposit-by-share'),
        enabled: enabled,
      ),
      AppChoice(
        value: false,
        label: l10n.quoteDepositByAmount,
        key: const ValueKey('quote-deposit-by-amount'),
        enabled: enabled,
      ),
    ],
    selected: _byShare.value,
    onSelected: (byShare) {
      _byShare.value = byShare;
      chosen();
    },
  );
}
