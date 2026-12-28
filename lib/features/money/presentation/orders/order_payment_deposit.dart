// SPDX-License-Identifier: AGPL-3.0-or-later
// What the form of an order's payment says under the amount: the deposit invoice the payment makes, what is missing for
// it, or why the payment is refused. The server answers for each amount and day; an old answer never stands beside a new one.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/problem_report.dart' show causeUnknown;
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_durations.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/customer_order.dart';
import '../../providers/billing_customer_names.dart' show billingCustomersReadableProvider;
import '../../providers/billing_customer_providers.dart';
import '../invoicing/customer_details_way.dart';
import '../standalone/standalone_missing_text.dart';
import '../widgets/register_payment_sheet.dart';
import 'order_text.dart';

/// The customer of an order whose details a deposit invoice needs, in the business [workspaceId].
typedef OrderDepositCustomer = ({String workspaceId, String id, String name});

/// Asks the server about each amount and day of one opened form and says its answer.
class OrderPaymentDepositAnswer extends PaymentAnswer {
  OrderPaymentDepositAnswer({required this.ask, required this.customer});

  /// Asks what a payment of this amount that came in on this day makes.
  final Future<CommandOutcome<PaymentDeposit>> Function(int amountMinor, DateTime paidOn) ask;

  /// Whose details complete the invoice.
  final OrderDepositCustomer customer;

  /// The payment the form holds; null while its amount or its day is missing.
  ({int minor, DateTime paidOn})? _entry;
  CommandOutcome<PaymentDeposit>? _said;
  Timer? _resting;
  bool _vatChanged = false;
  bool _gone = false;

  /// The answer for the payment the form holds; null while it is awaited, refused or unread.
  PaymentDeposit? get _deposit => switch (_said) {
    CommandDone(:final value) => value,
    _ => null,
  };

  /// The VAT that was shown and is sent along; null when no deposit invoice was announced.
  int? get shownVatMinor => _deposit?.state == PaymentDepositState.made ? _deposit?.vatMinor : null;

  @override
  void entryChanged(int? minor, DateTime? paidOn) {
    final entry = _entryOf(minor, paidOn);
    if (entry == _entry) return;
    final first = _entry == null && _said == null && _resting == null;
    _entry = entry;
    _said = null;
    _vatChanged = false;
    _resting?.cancel();
    if (entry != null) _resting = Timer(first ? Duration.zero : AppDurations.searchDebounce, () => unawaited(_read()));
    notifyListeners();
  }

  static ({int minor, DateTime paidOn})? _entryOf(int? minor, DateTime? paidOn) =>
      minor == null || paidOn == null ? null : (minor: minor, paidOn: paidOn);

  /// Asks again for the payment that stands: the answer could not be read, or its VAT changed since it was shown.
  void askAgain({bool vatChanged = false}) {
    _said = null;
    _vatChanged = vatChanged;
    notifyListeners();
    unawaited(_read());
  }

  Future<void> _read() async {
    final entry = _entry;
    if (entry == null || _gone) return;
    final said = await ask(entry.minor, entry.paidOn);
    // the amount or the day changed or the form closed while the server worked: this answer belongs to nothing any more
    if (_gone || entry != _entry) return;
    _said = said;
    notifyListeners();
  }

  @override
  bool readyFor(int? minor, DateTime? paidOn) => _deposit != null && _entryOf(minor, paidOn) == _entry;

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
    final minor = _entry?.minor;
    if (minor == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final error = TextStyle(color: Theme.of(context).colorScheme.error);
    final children = switch (_said) {
      null => [const LinearProgressIndicator(key: ValueKey('order-payment-deposit-asking'))],
      CommandDone(value: PaymentDeposit(state: PaymentDepositState.none)) => const <Widget>[],
      CommandDone(value: PaymentDeposit(state: PaymentDepositState.made, :final vatMinor)) => [
        Text(
          vatMinor == 0
              ? l10n.orderDepositWillBeMadeNoVat(format.money(minor))
              : l10n.orderDepositWillBeMade(format.money(minor), format.money(vatMinor)),
          key: const ValueKey('order-payment-deposit-made'),
        ),
      ],
      CommandDone(value: PaymentDeposit(state: PaymentDepositState.missing, :final missing)) => [
        Text(
          l10n.orderDepositCannotBeMade(standaloneMissingList(l10n, missing)),
          key: const ValueKey('order-payment-deposit-missing'),
        ),
        OrderDepositWays(missing: missing, customer: customer, onLeave: () => Navigator.of(context).pop(false)),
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
class OrderDepositWays extends ConsumerWidget {
  const OrderDepositWays({super.key, required this.missing, required this.customer, this.onLeave});

  final List<String> missing;
  final OrderDepositCustomer customer;

  /// Closes the form the ways stand on before one is taken.
  final VoidCallback? onLeave;

  /// Opens the customer's record where the business keeps one, and otherwise what a member's details are entered in.
  void _openCustomer(BuildContext context, WidgetRef ref, CustomerDetailsWay way, {required bool kept}) {
    if (kept) return unawaited(context.push<void>(Routes.moneyCustomer(customer.id)));
    unawaited(
      CustomerDetailsOpener(ref).open(
        context,
        way: way,
        workspaceId: customer.workspaceId,
        memberId: customer.id,
        name: customer.name,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final aboutCustomer = missing.any((m) => m.startsWith('buyer_'));
    final kept =
        aboutCustomer &&
        ref.watch(billingCustomersReadableProvider) &&
        (ref.watch(billingCustomersProvider(customer.workspaceId)).settled?.any((p) => p.subjectId == customer.id && !p.archived) ??
            false);
    final details = aboutCustomer ? customerDetailsWay(ref.watch, customer.workspaceId, customer.id) : CustomerDetailsWay.none;
    Widget way(String key, String label, void Function(BuildContext context) open) => TextButton(
      key: ValueKey('order-deposit-complete-$key'),
      onPressed: () {
        // the page below stays when the form these ways stand on is closed
        final below = Navigator.of(context).context;
        onLeave?.call();
        open(below);
      },
      child: Text(label),
    );
    return Wrap(
      spacing: AppSpacing.sm,
      children: [
        // somebody who left, and whom this person may not keep as a customer, has no page with a form
        if (kept || details != CustomerDetailsWay.none)
          way('customer', l10n.orderDepositCompleteCustomer, (below) => _openCustomer(below, ref, details, kept: kept)),
        if (missing.any((m) => m.startsWith('seller_')))
          way('business', l10n.orderDepositCompleteBusiness, (below) => unawaited(below.push<void>(Routes.legalIdentity))),
      ],
    );
  }
}
