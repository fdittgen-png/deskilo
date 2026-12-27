// SPDX-License-Identifier: AGPL-3.0-or-later
// What the form of an order's payment says under the amount: the deposit invoice the payment makes, what is missing for
// it, or why the payment is refused. The server answers for each amount; an old answer never stands beside a new one.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/problem_report.dart' show causeUnknown;
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_durations.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/customer_order.dart';
import '../standalone/standalone_missing_text.dart';
import '../widgets/register_payment_sheet.dart';
import 'order_text.dart';

/// Asks the server about each amount of one opened form and says its answer.
class OrderPaymentDepositAnswer extends PaymentAnswer {
  OrderPaymentDepositAnswer({required this.ask, required this.customerId});

  /// Asks what a payment of this amount makes.
  final Future<CommandOutcome<PaymentDeposit>> Function(int amountMinor) ask;
  final String customerId;

  int? _amount;
  CommandOutcome<PaymentDeposit>? _said;
  Timer? _resting;
  bool _vatChanged = false;
  bool _gone = false;

  /// The answer for the amount in the field; null while it is awaited, refused or unread.
  PaymentDeposit? get _deposit => switch (_said) {
    CommandDone(:final value) => value,
    _ => null,
  };

  /// The VAT that was shown and is sent along; null when no deposit invoice was announced.
  int? get shownVatMinor => _deposit?.state == PaymentDepositState.made ? _deposit?.vatMinor : null;

  @override
  void amountChanged(int? minor) {
    if (minor == _amount) return;
    final first = _amount == null && _said == null && _resting == null;
    _amount = minor;
    _said = null;
    _vatChanged = false;
    _resting?.cancel();
    if (minor != null) _resting = Timer(first ? Duration.zero : AppDurations.searchDebounce, () => unawaited(_read()));
    notifyListeners();
  }

  /// Asks again for the amount that stands: the answer could not be read, or its VAT changed since it was shown.
  void askAgain({bool vatChanged = false}) {
    _said = null;
    _vatChanged = vatChanged;
    notifyListeners();
    unawaited(_read());
  }

  Future<void> _read() async {
    final amount = _amount;
    if (amount == null || _gone) return;
    final said = await ask(amount);
    // the amount changed or the form closed while the server worked: this answer belongs to nothing any more
    if (_gone || amount != _amount) return;
    _said = said;
    notifyListeners();
  }

  @override
  bool readyFor(int? minor) => minor == _amount && _deposit != null;

  @override
  void dispose() {
    _gone = true;
    _resting?.cancel();
    super.dispose();
  }

  /// The [words] for an answer that could not be read, and the button that asks again.
  List<Widget> _unread(AppLocalizations l10n, String words, TextStyle error) => [
    Text(words, key: const ValueKey('order-payment-deposit-unread'), style: error),
    TextButton(
      key: const ValueKey('order-payment-deposit-again'),
      onPressed: askAgain,
      child: Text(l10n.billingCustomersRetry),
    ),
  ];

  @override
  Widget view(BuildContext context) {
    if (_amount == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final error = TextStyle(color: Theme.of(context).colorScheme.error);
    final children = switch (_said) {
      null => [const LinearProgressIndicator(key: ValueKey('order-payment-deposit-asking'))],
      CommandDone(value: PaymentDeposit(state: PaymentDepositState.none)) => const <Widget>[],
      CommandDone(value: PaymentDeposit(state: PaymentDepositState.made, :final vatMinor)) => [
        Text(
          vatMinor == 0
              ? l10n.orderDepositWillBeMadeNoVat(format.money(_amount!))
              : l10n.orderDepositWillBeMade(format.money(_amount!), format.money(vatMinor)),
          key: const ValueKey('order-payment-deposit-made'),
        ),
      ],
      CommandDone(value: PaymentDeposit(state: PaymentDepositState.missing, :final missing)) => [
        Text(
          l10n.orderDepositCannotBeMade(standaloneMissingList(l10n, missing)),
          key: const ValueKey('order-payment-deposit-missing'),
        ),
        OrderDepositWays(missing: missing, customerId: customerId, onLeave: () => Navigator.of(context).pop(false)),
      ],
      CommandRefused(refusal: Refusal(cause: final OrderRefusal refusal)) => [
        Text(orderRefusalText(l10n, refusal, format: format), key: const ValueKey('order-payment-deposit-refused'), style: error),
      ],
      CommandUnreached() => _unread(l10n, l10n.orderDepositUnread, error),
      _ => _unread(l10n, causeUnknown(l10n, l10n.orderDepositUnread), error),
    };
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.xs,
        children: [
          if (_vatChanged) Text(l10n.orderDepositVatChanged, key: const ValueKey('order-payment-deposit-changed'), style: error),
          ...children,
        ],
      ),
    );
  }
}

/// The ways to complete what a deposit invoice is [missing]: the customer's page, the details of the business.
class OrderDepositWays extends StatelessWidget {
  const OrderDepositWays({super.key, required this.missing, required this.customerId, this.onLeave});

  final List<String> missing;
  final String customerId;

  /// Closes the form the ways stand on before one is taken.
  final VoidCallback? onLeave;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget way(String key, String label, String address) => TextButton(
      key: ValueKey('order-deposit-complete-$key'),
      onPressed: () {
        final router = GoRouter.of(context);
        onLeave?.call();
        router.go(address);
      },
      child: Text(label),
    );
    return Wrap(
      spacing: AppSpacing.sm,
      children: [
        if (missing.any((m) => m.startsWith('buyer_')))
          way('customer', l10n.orderDepositCompleteCustomer, Routes.moneyCustomer(customerId)),
        if (missing.any((m) => m.startsWith('seller_')))
          way('business', l10n.orderDepositCompleteBusiness, Routes.legalIdentity),
      ],
    );
  }
}
