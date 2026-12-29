// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../domain/linked_invoice_delivery.dart';

/// What became of a delivered invoice, for the seller: one word and one sentence that explains it, and of a refusal the day
/// and the reason as plain text.
class LinkedBecameNote extends ConsumerWidget {
  /// Of [delivery], at the business shown as [business].
  const LinkedBecameNote({required this.delivery, required this.business, super.key});

  final LinkedInvoiceDelivery delivery;
  final String business;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final day = delivery.refusedOn;
    final (word, sentence) = switch (delivery.became) {
      null => (null, ''),
      LinkedBecame.handedOver => (l10n.linkedBecameHandedOver, l10n.linkedBecameHandedOverHint(business)),
      LinkedBecame.unopened => (l10n.linkedBecameUnopened, l10n.linkedBecameUnopenedHint(business)),
      LinkedBecame.refused => (
        day == null
            ? l10n.linkedBecameRefused
            : l10n.linkedBecameRefusedOn(appFormatOf(context).dates(DateShape.date).format(day)),
        l10n.linkedBecameRefusedHint(business),
      ),
    };
    if (word == null) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('linked-invoice-became'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(word, style: Theme.of(context).textTheme.labelLarge),
        Text(sentence),
        if (delivery.refusedReason.isNotEmpty) Text(delivery.refusedReason, key: const ValueKey('linked-invoice-refused-reason')),
      ],
    );
  }
}
