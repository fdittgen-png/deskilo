// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/payment_intent.dart';
import '../../domain/payment_provider.dart';
import '../payment_provider_labels.dart';

/// #1637 — what became of the member's online payments for the browsed
/// month, told truthfully. A session the provider has not confirmed is
/// PENDING: the balance keeps showing what is owed and the reference is
/// there to quote if it never settles. A refused or expired one is
/// FAILED: nothing was credited. A captured one needs no card — its
/// credit is on the bill. Only the webhook's ledger posting ever says
/// "paid"; the provider's redirect back to the app never does. #3905 — one
/// the provider REVERSED (a refund or a dispute) is said too: the business
/// corrects the balance.
class OnlinePaymentStatusCard extends StatelessWidget {
  const OnlinePaymentStatusCard({
    super.key,
    required this.intents,
    required this.currencyCode,
  });

  /// The member's own attempts (any period); the card picks its own.
  final List<PaymentIntent> intents;
  final String currencyCode;

  /// The attempts worth a line: pending ones, and failed ones that no
  /// later capture of the same month has superseded.
  static List<PaymentIntent> shown(List<PaymentIntent> intents, String period) {
    final ofMonth = intents.where((i) => i.period == period).toList();
    final captured = ofMonth.any((i) => i.state == PaymentIntentStatus.captured);
    return [
      for (final i in ofMonth)
        if (switch (i.state) {
          PaymentIntentStatus.created || PaymentIntentStatus.reversed => true,
          PaymentIntentStatus.failed => !captured,
          PaymentIntentStatus.captured || PaymentIntentStatus.unknown => false,
        })
          i,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final currency = appFormatOf(context).moneyIn(currencyCode);
    return Card(
      key: const ValueKey('online-payment-status-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final intent in intents)
            ListTile(
              key: ValueKey('online-payment-${intent.status}-${intent.id}'),
              leading: Icon(
                switch (intent.state) {
                  PaymentIntentStatus.failed => Icons.error_outline,
                  PaymentIntentStatus.reversed => Icons.undo_outlined,
                  PaymentIntentStatus.created ||
                  PaymentIntentStatus.captured ||
                  PaymentIntentStatus.unknown => Icons.hourglass_top_outlined,
                },
                color: intent.state == PaymentIntentStatus.failed
                    ? scheme.error
                    : null,
              ),
              title: Text(switch (intent.state) {
                PaymentIntentStatus.failed => l10n.payOnlineFailedTitle,
                PaymentIntentStatus.reversed => l10n.payOnlineReversedTitle,
                PaymentIntentStatus.created ||
                PaymentIntentStatus.captured ||
                PaymentIntentStatus.unknown => l10n.payOnlinePendingTitle,
              }),
              subtitle: Text(_detail(l10n, intent, currency)),
              // what the provider reported stands on the page of the payment
              onTap: intent.state == PaymentIntentStatus.reversed
                  ? () => context.push(Routes.moneyOnlinePayment(intent.id))
                  : null,
              trailing: intent.state == PaymentIntentStatus.reversed ? const Icon(Icons.chevron_right) : null,
            ),
        ],
      ),
    );
  }

  String _detail(
    AppLocalizations l10n,
    PaymentIntent intent,
    MoneyFormat currency,
  ) {
    final provider = PaymentProvider.fromWire(intent.provider);
    final via = provider == null
        ? intent.provider
        : paymentProviderLabel(l10n, provider);
    final amount = currency.formatMinor(intent.amountCents);
    return switch (intent.state) {
      PaymentIntentStatus.failed =>
        l10n.payOnlineFailedDetail(intent.reference, amount, via),
      // #3925 — the amount the provider reversed, when it is part of it.
      PaymentIntentStatus.reversed => switch (intent.reversedMinor(currencyCode)) {
        final part? when part != intent.amountCents =>
          l10n.payOnlineReversedPartDetail(
            intent.reference,
            amount,
            via,
            currency.formatMinor(part),
          ),
        _ => l10n.payOnlineReversedDetail(intent.reference, amount, via),
      },
      PaymentIntentStatus.created ||
      PaymentIntentStatus.captured ||
      PaymentIntentStatus.unknown =>
        l10n.payOnlinePendingDetail(intent.reference, amount, via),
    };
  }
}
