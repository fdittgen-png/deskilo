// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Atelier Plume, 2 rentals, €120.00 incl. VAT" with Invoice: what a customer's rentals come to while no invoice has taken
// them. An entry of the invoicing home's "To do", and a line of the customer's own page.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../application/customer_rentals.dart';
import '../../providers/customer_rentals_providers.dart';
import '../../providers/rental_charge_providers.dart';
import 'invoicing_home.dart' show InvoicingSource;
import 'invoicing_home_parts.dart';
import 'invoicing_words.dart';

/// content-fit: the width from which the name, the count, the amount and the button stand in one row, at the normal text
/// size; narrower, the entry is a card.
const double _rowFrom = 480;

/// Opens a new invoice of [customerId] with their rentals up to today.
void openInvoiceOfRentals(BuildContext context, String customerId) =>
    unawaited(context.push<void>(Routes.invoicingRentalsOf(customerId)));

/// The entries of [rentals] in "To do". With [first] no other entry stands before them, so the first has the filled button.
List<Widget> customerRentalsEntries(
  List<CustomerRentals> rentals, {
  required bool first,
  required ValueChanged<String>? onInvoice,
}) => [
  for (final (i, r) in rentals.indexed)
    CustomerRentalsEntry(
      key: ValueKey('customer-rentals-${r.customerId}'),
      rentals: r,
      primary: first && i == 0,
      onInvoice: () => onInvoice?.call(r.customerId),
    ),
];

/// One customer's rentals to invoice, with the button that opens their invoice.
class CustomerRentalsEntry extends StatelessWidget {
  const CustomerRentalsEntry({super.key, required this.rentals, required this.onInvoice, this.primary = false});

  final CustomerRentals rentals;
  final VoidCallback onInvoice;

  /// The first entry of "To do": its button is the screen's filled one.
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final amounts = amountsOf(appFormatOf(context), rentals.tally);
    final count = l.rentalsDueCount(rentals.tally.count);
    final amount = rentals.withVat ? l.rentalsDueWithVat(amounts) : amounts;
    final name = Text(rentals.customer, style: theme.textTheme.titleSmall);
    final quiet = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final figures = Text(l.dotPair(count, amount), style: quiet);
    final key = ValueKey('customer-rentals-invoice-${rentals.customerId}');
    final label = Text(l.rentalsDueInvoice);
    final button = primary
        ? FilledButton(key: key, onPressed: onInvoice, child: label)
        : FilledButton.tonal(key: key, onPressed: onInvoice, child: label);
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth < MediaQuery.textScalerOf(context).scale(_rowFrom)
          ? DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: theme.colorScheme.outlineVariant),
                borderRadius: AppRadius.lgAll,
              ),
              child: Padding(
                padding: AppSpacing.mdAll,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.sm,
                  children: [name, figures, button],
                ),
              ),
            )
          : Row(
              spacing: AppSpacing.md,
              children: [
                // the figures stand under the name: beside it they leave a long name no room in the desk's column
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [name, figures]),
                ),
                button,
              ],
            ),
    );
  }
}

/// The same line on the page of [customerId]: nothing while they have no rental to invoice or the person may not invoice
/// one, and a sentence with Try again when the rentals could not be read.
class RentalsOfCustomer extends ConsumerWidget {
  const RentalsOfCustomer({super.key, required this.customerId});

  final String customerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final line = switch (ref.watch(customersWithRentalsDueProvider)) {
      // #4414 kept: the named source with its Try again, as the invoicing home says it
      AsyncError() => InvoicingFailedSource(
        source: InvoicingSource.rentals,
        onRetry: () => ref.invalidate(rentalsToInvoiceProvider),
      ),
      AsyncData(:final value) => switch (value.where((r) => r.customerId == customerId).firstOrNull) {
        final rentals? => CustomerRentalsEntry(
          rentals: rentals,
          onInvoice: () => openInvoiceOfRentals(context, customerId),
        ),
        null => null,
      },
      _ => null,
    };
    return line == null
        ? const SizedBox.shrink()
        : Padding(padding: const EdgeInsets.only(top: AppSpacing.md), child: line);
  }
}
