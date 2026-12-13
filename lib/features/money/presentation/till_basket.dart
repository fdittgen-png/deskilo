// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- the till's basket: the lines with their exact quantity and the price the server gave them, the total, the
// refusal of the last act in words, and the one way on (pay, or the next customer once it is paid).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/money_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/till_price_refusal.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/counter_till.dart';
import '../domain/till_drawer.dart' show TillDrawerTransport, TillReceiptOffer;
import '../domain/till_layout.dart' show TillFunction, TillWidgetKind;
import '../domain/till_offline.dart';
import 'till_card_panel.dart';
import 'till_keypad_pad.dart';
import 'till_offline_mode.dart';
import 'till_offline_panel.dart';
import 'till_print_panel.dart';
import 'till_selection.dart';
import 'till_session.dart';
import 'till_text.dart';

export 'till_discount_approval_dialog.dart' show askTillDiscountApproval;
export 'till_lot_choice.dart' show chooseTillLot;

class TillBasket extends StatelessWidget {
  const TillBasket({
    super.key,
    required this.state,
    required this.onQuantity,
    required this.onRemove,
    required this.onPay,
    required this.onNext,
    required this.onRetry,
    required this.onConfirm,
    this.offline = const TillOfflineStatus(),
    this.onSendOffline,
    this.onDiscardOffline,
    this.onRepairOffline,
    this.onReadOfflineAgain,
    this.receiptOffer,
    this.drawerTransport,
    this.onReceipt,
    this.onCard,
    this.onCardAnswer,
    this.onLot,
    this.onAskApproval,
    this.note,
    this.customer = '',
  });

  final TillState state;
  final void Function(int index) onQuantity;
  final void Function(int index) onRemove;
  final VoidCallback onPay;
  final VoidCallback onNext;
  final VoidCallback onRetry;
  final VoidCallback onConfirm;

  /// #4373 -- what the till says of selling offline, and what its two actions do.
  final TillOfflineStatus offline;
  final VoidCallback? onSendOffline;
  final VoidCallback? onDiscardOffline;
  final VoidCallback? onRepairOffline;
  final VoidCallback? onReadOfflineAgain;

  /// #4366 -- what this till offers of the receipt once a sale is made; null is the device's printer setting.
  final TillReceiptOffer? receiptOffer;

  /// #4368 -- what opens this till's cash drawer; null leaves it to the device's printer setting.
  final TillDrawerTransport? drawerTransport;
  /// #4184 -- opens the frozen document of the sale just made.
  final void Function(String receiptId)? onReceipt;

  /// #4185 -- asks the terminal for the total by card; null where the till takes no card.
  final VoidCallback? onCard;

  /// #4185 -- records the terminal's answer to the card asked: `accepted`, `refused` or `unknown`.
  final void Function(String outcome)? onCardAnswer;

  /// #4575 -- asks a supervisor to approve the discount the server refused beyond the limit; null where the till cannot.
  final VoidCallback? onAskApproval;

  /// #4366 -- chooses the lot line [index] is sold from; null where the till reads no lots.
  final void Function(int index)? onLot;

  /// #4583 -- the customer's note of the sale and its action, under the lines; null where the till takes no note.
  final Widget? note;

  /// #4583 -- the name of the member the sale is made to, which its receipt prints; empty for nobody named.
  final String customer;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sold = state.sold;
    final draft = state.draft;
    final theme = Theme.of(context);
    final money = appFormatOf(context).moneyIn(sold?.totals.currency ?? draft?.totals.currency);
    final selection = ProviderScope.containerOf(context).read(tillSelectionProvider);
    return ListenableBuilder(
      listenable: selection,
      builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // the banner and the title scroll with the lines: only the footer is fixed, so a short phone basket never overflows
        Expanded(
          child: ListView(
            children: [
              TillOfflinePanel(status: offline, onSend: onSendOffline, onDiscard: onDiscardOffline, onRepair: onRepairOffline, onReadAgain: onReadOfflineAgain),
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.sm),
                child: Row(
                  children: [
                    Expanded(child: Text(l10n.tillBasketTitle, style: theme.textTheme.titleMedium)),
                    HelpDot(l10n.tillBasketTitle, anchor: MoneyHelpAnchor.moneyTillBasket),
                  ],
                ),
              ),
              if (state.empty)
                Padding(padding: const EdgeInsets.all(AppSpacing.lg), child: Text(l10n.tillBasketEmpty, textAlign: TextAlign.center))
              else
                for (var i = 0; i < state.lines.length; i++)
                  _Line(
                    selected: selection.selectedIn(state.lines) == i,
                    line: state.lines[i],
                    priced: draft != null && i < draft.lines.length ? draft.lines[i] : null,
                    tracks: sold?.tracksOf(i + 1) ?? const [],
                    money: money,
                    onQuantity: sold == null && !state.unconfirmed
                        ? () {
                            selection.select(i, state.lines);
                            onQuantity(i);
                          }
                        : null,
                    onRemove: sold == null && !state.unconfirmed ? () => onRemove(i) : null,
                    onLot: sold == null && !state.unconfirmed && onLot != null && state.lines[i].pieces.isEmpty ? () => onLot!(i) : null,
                  ),
              if (note != null) Padding(padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm), child: note),
            ],
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: _bottom(sold, money),
        ),
      ],
    ),
    );
  }

  /// What the fixed bottom of the basket shows: the sale made, its answer awaited, the card asked, or the footer to pay.
  Widget _bottom(TillSold? sold, MoneyFormat money) => sold != null
                ? _Sold(
                    sold: sold,
                    change: state.change,
                    money: money,
                    offlineSale: offline.sale,
                    onNext: state.busy ? null : onNext,
                    // a sale recorded offline has no frozen document until the server has received it
                    onReceipt: onReceipt == null || offline.sale != null ? null : () => onReceipt!(sold.receiptId),
                    print: switch ((offline.sale, state.draft)) {
                      (final OfflineSale sale, _) => TillPrintPanel.offline(sold: sold, offline: sale, offer: receiptOffer, drawer: drawerTransport),
                      (null, final TillDraft draft) => TillPrintPanel(sold: sold, draft: draft, lines: state.lines, changeMinor: state.change ?? 0, cash: state.soldCash, offer: receiptOffer, drawer: drawerTransport, onShare: onReceipt == null ? null : () => onReceipt!(sold.receiptId), customer: customer),
                      _ => null,
                    },
                  )
                : state.unconfirmed
                ? _Unconfirmed(state: state, onConfirm: onConfirm)
                : state.card != null
                ? TillCardPanel(state: state, money: money, onAnswer: onCardAnswer, onNext: onNext)
                : _Footer(state: state, money: money, offline: offline.active, onPay: onPay, onRetry: onRetry, onCard: offline.active ? null : onCard, onAskApproval: offline.active ? null : onAskApproval);
}

class _Line extends StatelessWidget {
  const _Line({this.selected = false, required this.line, required this.priced, required this.money, required this.onQuantity, required this.onRemove, this.onLot, this.tracks = const []});

  /// #4448 -- the line the tools of the till work on.
  final bool selected;
  final TillLine line;
  final TillPricedLine? priced;

  /// #4436 -- the track IDs the line took, once sold: the lots with their quantities, the pieces by their tags.
  final List<TillTrack> tracks;
  final MoneyFormat money;
  final VoidCallback? onQuantity;
  final VoidCallback? onRemove;

  /// #4366 -- chooses the lot the line is sold from; null where the line cannot change (sold, or named pieces).
  final VoidCallback? onLot;

  /// The quantity and unit, what the line was confirmed for (age) and what it is (a deposit), and the track IDs once sold.
  Widget _subtitle(AppLocalizations l10n, AppFormat format) {
    final text = Text(
      [
        format.quantityText(line.quantity, unit: line.unit), // #4818 the locale's decimal separator, never a raw point
        if (line.askedMinor case final asked?) l10n.tillAskedLine(money.formatMinor(asked)),
        if (line.askedMinor case final asked? when priced != null && priced!.grossMinor != asked) l10n.tillAskedRounded(money.formatMinor(priced!.grossMinor)),
        if (line.ageConfirmed != null) l10n.tillAgeConfirmedLine('${line.ageConfirmed}'),
        if (line.depositFor != null) l10n.tillDepositLine,
        if (line.returned) l10n.tillReturnedLine,
        if (line.lot case final lot?) l10n.tillLotLine(lot.code),
        if (line.discountApprovedBy case final by?) l10n.tillDiscountApprovedBy(by),
      ].join(' · '),
    );
    if (tracks.isEmpty) return text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [text, Text(tillTracksText(l10n, tracks), key: ValueKey('till-tracks-${line.itemId}'))],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // #4872 -- a layout's basket cell may be narrow (half a phone): the price and the buttons take at most a little under
    // half the line, smaller when they must, so the name keeps its room
    return LayoutBuilder(builder: (context, box) => ListTile(
      key: ValueKey('till-line-${line.itemId}'),
      selected: selected,
      title: Text(line.name, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: _subtitle(l10n, appFormatOf(context)),
      onTap: onQuantity,
      trailing: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: box.maxWidth * 0.45),
        child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (priced != null) Text(money.formatMinor(priced!.grossMinor)),
          if (onLot != null)
            IconButton(key: ValueKey('till-lot-${line.itemId}'), tooltip: l10n.tillLotChoose, icon: const Icon(Icons.inventory_2_outlined), onPressed: onLot),
          IconButton(
            key: ValueKey('till-remove-${line.itemId}'),
            tooltip: l10n.tillRemoveLine(line.name),
            icon: const Icon(Icons.close),
            onPressed: onRemove,
          ),
        ],
      ),
      ),
      ),
    ));
  }
}

/// The sale was sent and its answer did not come: only confirming it is offered, so it is never made twice.
class _Unconfirmed extends StatelessWidget {
  const _Unconfirmed({required this.state, required this.onConfirm});

  final TillState state;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final problem = state.problem;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (problem != null) Text(tillProblemText(l10n, problem), key: const ValueKey('till-problem'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
        const FormGap(),
        FilledButton(
          key: const ValueKey('till-confirm'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          onPressed: state.busy ? null : onConfirm,
          child: Text(l10n.tillConfirmSale),
        ),
      ],
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.state, required this.money, required this.offline, required this.onPay, required this.onRetry, required this.onCard, required this.onAskApproval});

  final TillState state;
  final MoneyFormat money;

  /// Selling offline: the tax is not split on the device, so it is not shown.
  final bool offline;
  final VoidCallback onPay;
  final VoidCallback onRetry;
  final VoidCallback? onCard;
  final VoidCallback? onAskApproval;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final draft = state.draft;
    final problem = state.problem;
    final theme = Theme.of(context);
    // the till's layout may show the total and hold the Take cash and Take card keys: then the basket leaves them out
    return ValueListenableBuilder<Set<Enum>>(
      valueListenable: ProviderScope.containerOf(context).read(tillLaidOutProvider),
      builder: (context, laid, _) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (draft != null) ...[
          if (!laid.contains(TillWidgetKind.totalDisplay))
            Text(
              l10n.tillTotalDue(money.formatMinor(draft.totals.grossMinor)),
              key: const ValueKey('till-total'),
              style: theme.textTheme.titleLarge,
            ),
          if (!offline) Text(l10n.tillTaxIncluded(money.formatMinor(draft.totals.taxMinor))),
        ] else if (state.busy)
          Text(l10n.tillPricing),
        if (problem != null) ...[
          const FormGap.small(),
          Text(tillProblemText(l10n, problem), key: const ValueKey('till-problem'), style: TextStyle(color: theme.colorScheme.error)),
        ],
        if (draft == null && problem != null && !state.busy && !state.empty) ...[
          const FormGap.small(),
          OutlinedButton(key: const ValueKey('till-reprice'), onPressed: onRetry, child: Text(l10n.tillRetry)),
        ],
        // #4575 -- a discount beyond the limit: someone who holds the right may approve it here
        if (onAskApproval != null && problem != null && !state.busy && tillPriceRefusalOf(problem)?.reason == TillPriceRefusal.discountBeyond) ...[
          const FormGap.small(),
          OutlinedButton(key: const ValueKey('till-discount-ask'), onPressed: onAskApproval, child: Text(l10n.tillDiscountApproveAsk)),
        ],
        const FormGap(),
        ..._pay(l10n, laid, payable: draft != null && !state.busy),
      ],
    ),
    );
  }

  /// Take cash and Take card, but not the ones the till's layout already holds.
  List<Widget> _pay(AppLocalizations l10n, Set<Enum> laid, {required bool payable}) => [
    if (!laid.contains(TillFunction.payCash))
      FilledButton(
        key: const ValueKey('till-pay'),
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
        onPressed: payable ? onPay : null,
        child: Text(l10n.tillPayCash),
      ),
    if (onCard != null && !laid.contains(TillFunction.payCard)) ...[
      const FormGap.small(),
      OutlinedButton(
        key: const ValueKey('till-pay-card'),
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
        onPressed: payable ? onCard : null,
        child: Text(l10n.counterSalePayCard),
      ),
    ],
  ];
}

class _Sold extends StatelessWidget {
  const _Sold({required this.sold, required this.change, required this.money, required this.offlineSale, required this.onNext, this.onReceipt, this.print});

  final TillSold sold;

  /// The sale as the device recorded it, when it was made offline: it has no receipt number yet.
  final OfflineSale? offlineSale;
  final int? change;
  final MoneyFormat money;
  final VoidCallback? onNext;
  final VoidCallback? onReceipt;

  /// #4368 -- the receipt on the till's printer, and the drawer; #4373 -- a sale recorded offline prints as one, without a number.
  final Widget? print;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.tillSoldTitle, style: theme.textTheme.titleLarge),
        if (offlineSale case final sale?) ...[
          Text(l10n.tillOfflineRecorded(sale.seq), key: const ValueKey('till-offline-receipt')),
          Text(l10n.tillOfflineNotSigned, key: const ValueKey('till-offline-not-signed')),
        ] else
          Text(l10n.tillReceiptNumber(sold.number), key: const ValueKey('till-receipt')),
        Text(l10n.tillTotalDue(money.formatMinor(sold.totals.grossMinor))),
        if (change != null && change! > 0)
          Text(l10n.tillChangeDue(money.formatMinor(change!)), key: const ValueKey('till-change'), style: theme.textTheme.titleMedium),
        if (onReceipt != null)
          TextButton.icon(
            key: const ValueKey('till-show-receipt'),
            icon: const Icon(Icons.receipt_long),
            style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: onReceipt,
            label: Text(l10n.tillReceiptShow),
          ),
        ?print,
        // #4820 -- one Next customer: the layout's key when it holds one, else this one
        if (!ProviderScope.containerOf(context).read(tillLaidOutProvider).value.contains(TillFunction.nextCustomer)) ...[
          const FormGap(),
          FilledButton(
            key: const ValueKey('till-next'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            onPressed: onNext,
            child: Text(l10n.tillNextCustomer),
          ),
        ],
      ],
    );
  }
}

/// Asks the quantity of [current]'s line as an exact decimal; answers what was typed, or null when cancelled. A weighed
/// item's weight is asked by `showTillWeighDialog`.
Future<String?> showTillQuantityDialog(BuildContext context, {required TillLine current}) =>
    showAppDialog<String>(context: context, builder: (_) => _QuantityDialog(current: current));

class _QuantityDialog extends StatefulWidget {
  const _QuantityDialog({required this.current});

  final TillLine current;

  @override
  State<_QuantityDialog> createState() => _QuantityDialogState();
}

class _QuantityDialogState extends State<_QuantityDialog> {
  late final TextEditingController _text = TextEditingController(text: widget.current.quantity);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(widget.current.name),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppTextField(
            key: const ValueKey('till-quantity'),
            controller: _text,
            label: l10n.tillQuantityTitle,
            helper: l10n.tillQuantityHint,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            autofocus: true,
            onSubmitted: (v) => Navigator.of(context).pop(v),
          ),
          TillKeypadPad(target: TillKeypadTarget(_text)),
        ],
      ),
      actions: [
        TextButton(key: const ValueKey('till-quantity-cancel'), onPressed: () => Navigator.of(context).pop(), child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
        FilledButton(
          key: const ValueKey('till-quantity-confirm'),
          onPressed: () => Navigator.of(context).pop(_text.text),
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    );
  }
}
