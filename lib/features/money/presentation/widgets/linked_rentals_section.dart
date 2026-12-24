// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On the page of linked businesses: what this business rents from those that hold it as a linked customer. Each rental
// says the place, the times and the charge in this person's formats; there is nothing to change here.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../domain/business_link.dart';
import '../../providers/billing_customer_providers.dart';
import '../screens/money_view_data.dart';
import 'billing_party_link_texts.dart';

/// The rentals by business; nothing while none is rented, or for whoever may not read them.
class LinkedRentalsSection extends ConsumerWidget {
  const LinkedRentalsSection({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!MoneyViewData.mayManagePurchases(ref)) return const SizedBox.shrink();
    final read = ref.watch(linkedRentalsProvider(workspaceId));
    final rented = [
      for (final l in read.value ?? const <LinkedRentals>[]) // empty-ok: a failed read is said below, with Try again
        if (l.rentals.isNotEmpty) l,
    ];
    // nothing stands here while the page still asks: most businesses rent nothing this way
    // #4414 kept: a failure is said below by the shared view
    if (rented.isEmpty && !read.hasError) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('linked-rentals'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        Text(context.l10n.linkedRentalsTitle, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        AsyncReadBody.part(
          value: read,
          retryKey: const ValueKey('linked-rentals-retry'),
          onRetry: () => ref.invalidate(linkedRentalsProvider(workspaceId)),
          refusal: (error) => billingPartyLinkReadRefusalText(context.l10n, error),
          data: (_) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final l in rented) _business(context, ref, l)],
          ),
        ),
      ],
    );
  }

  /// The rentals from one business under its name, which is an invented one while the app is being filmed.
  Widget _business(BuildContext context, WidgetRef ref, LinkedRentals l) => Padding(
    key: ValueKey('linked-rentals-${l.linkId}'),
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(filmedName(ref, l.linkId, l.business), style: Theme.of(context).textTheme.titleSmall),
        for (final rental in l.rentals) _rental(context, rental),
      ],
    ),
  );

  /// One rental, read out as one line: the place, from when until when, and the charge.
  Widget _rental(BuildContext context, LinkedRental rental) {
    final l10n = context.l10n;
    final format = personalFormatOf(context);
    final charge = rental.chargeCents;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(rental.place),
            Text(l10n.linkedRentalsSpan(format.dateTime(rental.from), format.dateTime(rental.until))),
            Text(charge == null ? l10n.linkedRentalsNoCharge : format.moneyNamed(rental.currency).formatMinor(charge)),
          ],
        ),
      ),
    );
  }
}
