// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a new invoice says about its customer's rentals, above the lines: which are not invoiced yet, with the box that
// takes them over, that some are not open any more, or that they could not be read.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../providers/rental_charge_providers.dart' show rentalsToInvoiceProvider;
import 'rental_take_over.dart';

/// The offer to take the rentals of the invoice's customer over.
class RentalOffer extends ConsumerWidget {
  const RentalOffer({super.key, required this.rentals, required this.workspaceId, required this.customer, required this.enabled});

  final RentalTakeOver rentals;
  final String workspaceId;
  final String? customer;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    if (rentals.gone != 0) {
      return InlineBanner(
        key: const ValueKey('rentals-gone'),
        icon: Icons.info_outline,
        severity: InlineBannerSeverity.info,
        text: switch (rentals.gone) {
          final count? => l.rentalsGone(count),
          null => l.rentalsNoneLeft,
        },
      );
    }
    if (!rentals.offered) return const SizedBox.shrink();
    // #4414 kept: RentalsUnread shows it in the shared banner
    if (ref.watch(rentalsToInvoiceProvider(workspaceId)) case AsyncError(:final error, isLoading: false)) {
      return RentalsUnread(error: error, onRetry: () => ref.invalidate(rentalsToInvoiceProvider(workspaceId)));
    }
    final due = rentalsOfferedTo(ref.watch, workspaceId, customer) ?? const [];
    if (due.isEmpty) return const SizedBox.shrink();
    final amount = due.fold(0, (sum, r) => sum + r.amountCents);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCheckbox(
        key: const ValueKey('rentals-take-over'),
        value: rentals.taken,
        title: l.rentalsTakeOver(due.length, appFormatOf(context).money(amount, currency: due.first.currency)),
        onChanged: enabled ? (_) => rentals.toggle() : null,
      ),
    );
  }
}

/// Says that the rentals to invoice could not be read, and why, with the way to try again.
class RentalsUnread extends StatelessWidget {
  const RentalsUnread({super.key, required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(context.l10n.rentalsToInvoiceUnread, key: const ValueKey('rentals-unread')),
      ReadFailureBanner(error: error, onRetry: onRetry, retryKey: const ValueKey('rentals-unread-retry')),
    ],
  );
}
