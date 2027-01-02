// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- the till's basket: the lines with their exact quantity and the price the server gave them, the total, the
// refusal of the last act in words, and the one way on (pay, or the next customer once it is paid).
import 'dart:math' as math;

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
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/counter_till.dart';
import '../domain/till_drawer.dart' show TillDrawerTransport, TillReceiptOffer;
import '../domain/till_offline.dart';
import '../domain/till_pay_place.dart' show tillOnPhone;
import 'till_card_panel.dart';
import 'till_keypad_pad.dart';
import 'till_offline_mode.dart';
import 'till_offline_panel.dart';
import 'till_pay_bar.dart';
import 'till_print_panel.dart';
import 'till_selection.dart';
import 'till_session.dart';
import 'till_text.dart';
import 'widgets/purchase_labels.dart';

export 'till_discount_approval_dialog.dart' show askTillDiscountApproval;
export 'till_lot_choice.dart' show chooseTillLot;

/// The part of the basket a widget shows: on a phone its lines and its payment stand apart.
enum TillBasketPart { whole, lines, payment }

/// The most of a phone's till that the bottom of the basket takes, whatever it has to say.
const double tillBarShare = 0.7;

/// The height under which a basket shows its payment and no lines: a phone held wide, with its keyboard open.
const double _paymentAlone = 160;

/// The narrowest basket whose two pay keys stand beside each other.
const double _besideEachOther = 300;

/// The till's basket: its lines, and under them the payment, the sale made or the card's answer.
class TillBasket extends StatelessWidget {
  const TillBasket({
    super.key,
    this.part = TillBasketPart.whole,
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
    this.onVoucher,
    this.onRemoveVoucher,
    this.onLot,
    this.onAskApproval,
    this.note,
    this.customer = '',
  });

  /// What of the basket is shown here.
  final TillBasketPart part;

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

  /// Takes meal vouchers for the sale; null where the business takes none, and while the till sells offline.
  final VoidCallback? onVoucher;

  /// Hands the vouchers of the sale back.
  final VoidCallback? onRemoveVoucher;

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
    final sold = state.sold;
    final money = appFormatOf(context).moneyIn(sold?.totals.currency ?? state.draft?.totals.currency);
    if (part == TillBasketPart.payment) return _bottom(sold, money, compact: true);
    if (part == TillBasketPart.lines) return _lines(context, money);
    final window = MediaQuery.sizeOf(context);
    final phone = tillOnPhone(width: window.width, height: window.height);
    return LayoutBuilder(
      builder: (context, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _lines(context, money)),
          const Divider(height: 1),
          ConstrainedBox(
            // on a phone some of the lines stay in sight whatever the bottom has to say, unless there is room for the
            // payment alone
            constraints: BoxConstraints(maxHeight: math.max(0, (box.maxHeight - 1) * (phone && box.maxHeight > _paymentAlone ? tillBarShare : 1))),
            // content-fit: two keys stand side by side only where their words stay readable
            child: _bottom(sold, money, compact: phone && box.maxWidth >= _besideEachOther),
          ),
        ],
      ),
    );
  }

  /// The lines with what stands over and under them. The banner and the title scroll with the lines: only the bottom is
  /// fixed, so a short phone basket never overflows.
  Widget _lines(BuildContext context, MoneyFormat money) {
    final l10n = context.l10n;
    final sold = state.sold;
    final draft = state.draft;
    final open = sold == null && !state.unconfirmed;
    final selection = ProviderScope.containerOf(context).read(tillSelectionProvider);
    return ListenableBuilder(
      listenable: selection,
      builder: (context, _) => ListView(
        children: [
          TillOfflinePanel(status: offline, onSend: onSendOffline, onDiscard: onDiscardOffline, onRepair: onRepairOffline, onReadAgain: onReadOfflineAgain),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.sm),
            child: Row(
              children: [
                Expanded(child: Text(l10n.tillBasketTitle, style: Theme.of(context).textTheme.titleMedium)),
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
                onQuantity: open
                    ? () {
                        selection.select(i, state.lines);
                        onQuantity(i);
                      }
                    : null,
                onRemove: open ? () => onRemove(i) : null,
                onLot: open && onLot != null && state.lines[i].pieces.isEmpty ? () => onLot!(i) : null,
              ),
          if (note != null) Padding(padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm), child: note),
        ],
      ),
    );
  }

  /// The fixed bottom of the basket; [compact] as a phone shows it.
  Widget _bottom(TillSold? sold, MoneyFormat money, {required bool compact}) => Padding(
    padding: compact ? const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm) : AppSpacing.mdAll,
    child: sold != null
        ? TillSoldPanel(
            sold: sold,
            change: state.change,
            money: money,
            offlineSale: offline.sale,
            onNext: state.busy ? null : onNext,
            // a sale recorded offline has no frozen document until the server has received it
            onReceipt: onReceipt == null || offline.sale != null ? null : () => onReceipt!(sold.receiptId),
            print: switch ((offline.sale, state.draft)) {
              (final OfflineSale sale, _) => TillPrintPanel.offline(sold: sold, offline: sale, offer: receiptOffer, drawer: drawerTransport),
              (null, TillDraft()) => TillPrintPanel(sold: sold, cash: state.soldCash, offer: receiptOffer, drawer: drawerTransport, onShare: onReceipt == null ? null : () => onReceipt!(sold.receiptId), customer: customer),
              _ => null,
            },
          )
        : state.unconfirmed && !state.cardPaid
        ? SingleChildScrollView(child: TillUnconfirmedPanel(state: state, onConfirm: onConfirm))
        : state.card != null
        ? SingleChildScrollView(child: TillCardPanel(state: state, money: money, onAnswer: onCardAnswer, onNext: onNext, onFinish: onConfirm))
        : TillPayFooter(
            state: state,
            money: money,
            offline: offline.active,
            compact: compact,
            onPay: onPay,
            onRetry: onRetry,
            onCard: offline.active ? null : onCard,
            onVoucher: onVoucher,
            onRemoveVoucher: onRemoveVoucher,
            onAskApproval: offline.active ? null : onAskApproval,
          ),
  );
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
        quantityTextInUnit(l10n, format, line.quantity, line.unit), // #4818 the locale's decimal separator, never a raw point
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
    // a layout's basket cell may be narrow (half a phone), or the words large: the price and the buttons then stand under
    // the name in their full size; beside it they take at most a little under half the line, so the name keeps its room
    return LayoutBuilder(builder: (context, box) {
      // content-fit: the price and two buttons beside a name of two words
      final under = box.maxWidth < _priceBeside * (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1, 1.25);
      final subtitle = _subtitle(l10n, appFormatOf(context));
      final acts = FittedBox(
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
      );
      return ListTile(
        key: ValueKey('till-line-${line.itemId}'),
        selected: selected,
        title: Text(line.name, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: under
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [subtitle, Align(alignment: AlignmentDirectional.centerEnd, child: acts)])
            : subtitle,
        onTap: onQuantity,
        trailing: under ? null : ConstrainedBox(constraints: BoxConstraints(maxWidth: box.maxWidth * 0.45), child: acts),
      );
    });
  }
}

/// The narrowest line of the basket, at the usual text size, whose price and buttons stand beside the name. Large words
/// raise it a little only: over the whole width of a phone the line stays low, so that more of them are in sight.
const double _priceBeside = 280;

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
