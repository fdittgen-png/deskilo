// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fixed bottom of the till's basket: the total with its tax and the pay keys, the sale made, or the sale whose answer
// did not come. On a phone the total is large and Take cash and Take card stand side by side; nothing scrolls them away,
// and they keep their place while a price is asked.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/money_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/trace/till_price_refusal.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/counter_till.dart';
import '../domain/till_layout.dart' show TillFunction, TillWidgetKind;
import '../domain/till_offline.dart';
import '../domain/till_pay_place.dart';
import 'till_selection.dart';
import 'till_session.dart';
import 'till_text.dart';

/// The sale was sent and its answer did not come: only confirming it is offered, so it is never made twice.
class TillUnconfirmedPanel extends StatelessWidget {
  const TillUnconfirmedPanel({super.key, required this.state, required this.onConfirm});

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

/// The narrowest bar with the total and the pay keys on one line: a phone held wide.
const double _oneLine = 600;

/// The width of a pay key beside the total of a wide bar.
const double _wideKey = 180;

/// The lowest pay key.
const double _keyHeight = 48;

/// The total to pay with its tax, what was refused, and the pay keys; the parts the till's layout shows are left out.
class TillPayFooter extends StatelessWidget {
  const TillPayFooter({super.key, required this.state, required this.money, required this.offline, required this.compact, required this.onPay, required this.onRetry, required this.onCard, required this.onAskApproval, this.onVoucher, this.onRemoveVoucher});

  final TillState state;
  final MoneyFormat money;

  /// Selling offline: the tax is not split on the device, so it is not shown.
  final bool offline;

  /// As a phone shows it: the total large, the keys side by side, and both in their place also over an empty basket.
  final bool compact;
  final VoidCallback onPay;
  final VoidCallback onRetry;
  final VoidCallback? onCard;
  final VoidCallback? onAskApproval;

  /// Takes meal vouchers; null where the business takes none.
  final VoidCallback? onVoucher;

  /// Hands the vouchers of the sale back.
  final VoidCallback? onRemoveVoucher;

  @override
  Widget build(BuildContext context) {
    // the till's layout may show the total and hold the Take cash and Take card keys: then the basket leaves them out
    return ValueListenableBuilder<TillInSight>(
      valueListenable: ProviderScope.containerOf(context).read(tillLaidOutProvider),
      builder: (context, laid, _) => LayoutBuilder(
        builder: (context, box) {
          final said = _said(context);
          // content-fit: the total and both keys on one line
          final wide = box.maxWidth >= _oneLine;
          // beside each other where the bar is wide, and where it is too low to stack them: a phone held wide with its
          // keyboard open
          final oneLine = compact && (wide || box.maxHeight < _leastHeight(context, oneLine: false));
          final totals = _withVoucher(context, _totals(context, laid, amountOnly: oneLine && !wide), iconOnly: oneLine && !wide);
          final keys = _pay(context, laid, payable: state.draft != null && !state.busy);
          final fixed = oneLine ? _besideTotals(totals, keys, wide: wide) : _underTotals(totals, keys);
          final body = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // what was refused scrolls in the room the payment leaves; the payment never moves out of sight for it
              if (said.isNotEmpty) Flexible(child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [...said, const FormGap.small()]))),
              fixed,
            ],
          );
          if (!box.maxHeight.isFinite || box.maxHeight >= _leastHeight(context, oneLine: oneLine)) return body;
          // lower than the payment itself: the keys at its end come first
          return SingleChildScrollView(reverse: true, child: fixed);
        },
      ),
    );
  }

  /// The total with the pay keys beside it, on one line.
  Widget _besideTotals(Widget? totals, List<Widget> keys, {required bool wide}) => Row(
    children: [
      Expanded(flex: 4, child: totals ?? const SizedBox.shrink()),
      for (final k in keys) ...[
        const SizedBox(width: AppSpacing.sm),
        if (wide) SizedBox(width: _wideKey, child: k) else Expanded(flex: 3, child: k),
      ],
    ],
  );

  /// The total over the pay keys: these side by side on a phone, one under the other on a larger window.
  Widget _underTotals(Widget? totals, List<Widget> keys) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ?totals,
      if (keys.isNotEmpty && !compact) const FormGap(),
      if (keys.isNotEmpty && compact) ...[
        const FormGap.small(),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, k) in keys.indexed) ...[if (i > 0) const SizedBox(width: AppSpacing.sm), Expanded(child: k)],
            ],
          ),
        ),
      ],
      if (!compact)
        for (final (i, k) in keys.indexed) ...[if (i > 0) const FormGap.small(), k],
    ],
  );

  /// About how high the total and the pay keys are at the reader's text size.
  double _leastHeight(BuildContext context, {required bool oneLine}) {
    final scaler = MediaQuery.textScalerOf(context);
    final keys = compact ? math.max(_keyHeight, scaler.scale(44)) : 120;
    final totals = scaler.scale(60);
    return oneLine ? math.max(keys, totals).toDouble() : keys + totals + AppSpacing.md;
  }

  /// The refusal of the last act in words, and what can be done about it; empty when there is none.
  List<Widget> _said(BuildContext context) {
    final problem = state.problem;
    return [
      if (state.voucherMinor > 0) _voucherLine(context),
      if (problem != null) ..._refused(context, problem),
    ];
  }

  /// What the vouchers pay of the sale, and the way to hand them back.
  Widget _voucherLine(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(child: Text(l10n.tillVoucherPays(money.formatMinor(state.voucherPaysMinor)), key: const ValueKey('till-voucher-pays'))),
        IconButton(
          key: const ValueKey('till-voucher-remove'),
          tooltip: l10n.tillVoucherRemove,
          icon: const Icon(Icons.close),
          onPressed: state.busy ? null : onRemoveVoucher,
        ),
      ],
    );
  }

  List<Widget> _refused(BuildContext context, Object problem) {
    final l10n = context.l10n;
    return [
      Text(tillProblemText(l10n, problem), key: const ValueKey('till-problem'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
      if (state.draft == null && !state.busy && !state.empty) ...[
        const FormGap.small(),
        OutlinedButton(key: const ValueKey('till-reprice'), onPressed: onRetry, child: Text(l10n.tillRetry)),
      ],
      // a discount beyond the limit: someone who holds the right may approve it here
      if (onAskApproval != null && !state.busy && tillPriceRefusalOf(problem)?.reason == TillPriceRefusal.discountBeyond) ...[
        const FormGap.small(),
        OutlinedButton(key: const ValueKey('till-discount-ask'), onPressed: onAskApproval, child: Text(l10n.tillDiscountApproveAsk)),
      ],
    ];
  }

  /// [totals] with the key for meal vouchers at its end, where the business takes them. The pay keys keep their place and size.
  Widget? _withVoucher(BuildContext context, Widget? totals, {required bool iconOnly}) {
    final take = onVoucher;
    if (totals == null || take == null) return totals;
    final label = context.l10n.counterSaleTenderMealVoucher;
    final onPressed = state.draft == null || state.busy || (state.toPayMinor ?? 0) <= 0 ? null : take;
    return Row(
      children: [
        Expanded(flex: 3, child: totals),
        const SizedBox(width: AppSpacing.sm),
        if (iconOnly)
          IconButton(key: const ValueKey('till-pay-voucher'), tooltip: label, icon: const Icon(Icons.restaurant), onPressed: onPressed)
        else
          Flexible(
            flex: 2,
            child: OutlinedButton(
              key: const ValueKey('till-pay-voucher'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, _keyHeight), padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs)),
              onPressed: onPressed,
              child: Text(label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          ),
      ],
    );
  }

  /// The total and under it the tax in it, or, once vouchers pay a part, what is left to pay and under it the total: both from one answer of the server, so neither is ever without the other, on
  /// two lines that are there too while the price is asked. Null for an empty basket on a larger window.
  /// With [amountOnly] the total is its amount alone, large beside the keys; a screen reader still hears the whole line.
  Widget? _totals(BuildContext context, TillInSight laid, {required bool amountOnly}) {
    if (!compact && state.empty) return null;
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final totals = state.draft?.totals;
    final large = compact ? theme.textTheme.headlineSmall?.strong : theme.textTheme.titleLarge;
    // one line each, smaller where a long amount needs it: a line more would move the pay keys
    Widget line(String text, TextStyle? style, {Key? key, String? heard}) {
      final height = MediaQuery.textScalerOf(context).scale(style?.fontSize ?? 14) * (style?.height ?? 1.4);
      return SizedBox(
        height: height.ceilToDouble(),
        child: FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Text(text, key: key, style: style, maxLines: 1, semanticsLabel: heard)),
      );
    }

    final total = laid.has(TillWidgetKind.totalDisplay);
    final split = state.voucherPaysMinor > 0;
    final due = totals == null ? '' : (split ? l10n.tillLeftToPay : l10n.tillTotalDue)(money.formatMinor(state.toPayMinor!));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!total)
          if (totals != null)
            line(
              amountOnly ? money.formatMinor(state.toPayMinor!) : due,
              large,
              key: const ValueKey('till-total'),
              heard: due,
            )
          else
            line(state.busy ? l10n.tillPricing : l10n.counterSaleTotalLabel, large),
        if (!offline)
          line(
            totals != null && split ? l10n.tillTotalDue(money.formatMinor(totals.grossMinor)) : totals != null ? l10n.tillTaxIncluded(money.formatMinor(totals.taxMinor)) : (total && state.busy ? l10n.tillPricing : ''),
            theme.textTheme.bodyMedium,
          ),
      ],
    );
  }

  /// Take cash and Take card, but not the ones the till's layout already holds.
  List<Widget> _pay(BuildContext context, TillInSight laid, {required bool payable}) {
    final l10n = context.l10n;
    final least = Size(0, compact ? _keyHeight : 56);
    final padding = compact ? const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs) : null;
    return [
      if (!laid.has(TillFunction.payCash))
        FilledButton(
          key: const ValueKey('till-pay'),
          style: FilledButton.styleFrom(minimumSize: least, padding: padding),
          onPressed: payable ? onPay : null,
          child: Text(l10n.tillPayCash, textAlign: TextAlign.center),
        ),
      if (onCard != null && !laid.has(TillFunction.payCard))
        OutlinedButton(
          key: const ValueKey('till-pay-card'),
          style: OutlinedButton.styleFrom(minimumSize: least, padding: padding),
          onPressed: payable ? onCard : null,
          child: Text(l10n.counterSalePayCard, textAlign: TextAlign.center),
        ),
    ];
  }
}

/// The sale just made: its receipt, its total, the change, and the way on to the next customer, which stays in sight.
class TillSoldPanel extends StatelessWidget {
  const TillSoldPanel({super.key, required this.sold, required this.change, required this.money, required this.offlineSale, required this.onNext, this.onReceipt, this.print});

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
        Flexible(
          child: SingleChildScrollView(
            child: Column(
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
              ],
            ),
          ),
        ),
        // one Next customer in sight: the layout's key when it holds one, else this one
        if (!ProviderScope.containerOf(context).read(tillLaidOutProvider).value.has(TillFunction.nextCustomer)) ...[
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
