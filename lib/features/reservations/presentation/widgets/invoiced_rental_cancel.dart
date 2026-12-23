// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Cancelling a booking whose rental is on an invoice: it goes through and leaves the invoice as it is. The person reads so
// before, and can go straight on to the credit note that takes the rental's line back.
import 'dart:async';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../money/domain/rental_charges.dart';
import '../../../money/presentation/invoicing/invoice_credit_note_sheet.dart';
import '../../../money/providers/money_providers.dart';
import '../../../money/providers/rental_charge_providers.dart';
import '../../domain/reservation.dart';

/// How long the question before a cancelling waits for one read; after that it is asked without what was not read.
const _readLimit = Duration(seconds: 5);

/// The invoice a rental is on and every invoice read with it: what a credit note is made from.
typedef _Creditable = ({Invoice invoice, List<Invoice> all});

/// The person's go-ahead to cancel a booking, given by [askBeforeCancelling].
class CancelGoAhead {
  const CancelGoAhead._({required this.asked, this._openCreditNote});

  /// Whether the person was asked here: the caller need not ask the same again.
  final bool asked;

  /// Opens the credit note; null when the person did not choose it.
  final VoidCallback? _openCreditNote;

  /// Called once the booking IS cancelled, never after a refusal: goes on to the credit note when that was chosen.
  void cancelled() => _openCreditNote?.call();
}

/// Called by every place that cancels a booking, before it does. Asks about the invoice when [reservation] is a rental on
/// one; for any other booking, and for an action that is not [cancelling], it asks nothing. Null when the person keeps the
/// booking or the screen was left meanwhile.
Future<CancelGoAhead?> askBeforeCancelling(
  BuildContext context,
  Reservation reservation, {
  bool cancelling = true,
}) async {
  if (!cancelling || !reservation.rented) return const CancelGoAhead._(asked: false);
  // the booking's sheet closes before the credit note opens: the navigator and the providers outlive it
  final navigator = Navigator.of(context, rootNavigator: true);
  final providers = ProviderScope.containerOf(context, listen: false);
  final rental = await _invoicedRental(providers, reservation);
  if (!context.mounted) return null;
  if (rental == null) return const CancelGoAhead._(asked: false);
  final credit = await _creditable(providers, rental);
  if (!context.mounted) return null;
  final choice = await showAppDialog<InvoicedCancelChoice>(
    context: context,
    builder: (_) => InvoicedRentalCancelDialog(invoiceNumber: rental.invoiceNumber, mayCredit: credit != null),
  );
  return switch (choice) {
    InvoicedCancelChoice.cancel => const CancelGoAhead._(asked: true),
    InvoicedCancelChoice.cancelAndCredit when credit != null => CancelGoAhead._(
      asked: true,
      openCreditNote: () {
        if (!navigator.mounted) return;
        final sheet = InvoiceCreditNoteSheet(
          navigator.context,
          credit.invoice,
          credit.all,
          wholeLineId: rental.lineId,
        );
        unawaited(sheet.show());
      },
    ),
    _ => null,
  };
}

/// The invoice [reservation]'s rental is on. Null when it is on none, and when that cannot be read (the read is refused to
/// whoever does not manage billing): not knowing it never keeps a booking from being cancelled.
Future<RentalOnInvoice?> _invoicedRental(ProviderContainer providers, Reservation reservation) async {
  try {
    final rentals = await providers
        .read(rentalChargeRepositoryProvider)
        .onInvoice(reservation.workspaceId, reservationId: reservation.id)
        .timeout(_readLimit);
    return rentals.firstOrNull;
  } on Object catch (e, st) {
    TraceLogger.instance.warn(
      'reservations',
      'the invoice of a rental being cancelled was not read',
      error: e,
      stackTrace: st,
    );
    return null;
  }
}

/// What a credit note of [rental]'s line is made from. Null when the person may issue none, when nothing is left of the
/// line, and when the invoices cannot be read: the credit note is then not offered.
Future<_Creditable?> _creditable(ProviderContainer providers, RentalOnInvoice rental) async {
  if (!providers.read(mayIssueCreditNotesProvider)) return null;
  try {
    final all = await providers.read(shownInvoicesReadProvider).timeout(_readLimit);
    final invoice = all.where((i) => i.id == rental.invoiceId).firstOrNull;
    if (invoice == null || !creditableLines(invoice, all).any((l) => l.lineId == rental.lineId)) return null;
    return (invoice: invoice, all: all);
  } on Object catch (e, st) {
    TraceLogger.instance.warn(
      'reservations',
      'the invoices were not read, so no credit note is offered',
      error: e,
      stackTrace: st,
    );
    return null;
  }
}

/// What the person chose for a booking that is on an invoice; closing the dialog keeps the booking too.
@visibleForTesting
enum InvoicedCancelChoice { keep, cancel, cancelAndCredit }

/// Says that the booking is on the invoice [invoiceNumber], which cancelling does not change, and asks what to do.
@visibleForTesting
class InvoicedRentalCancelDialog extends StatelessWidget {
  const InvoicedRentalCancelDialog({super.key, required this.invoiceNumber, required this.mayCredit});

  final String invoiceNumber;

  /// Whether the person can credit the rental's line: only then is it offered.
  final bool mayCredit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    void choose(InvoicedCancelChoice choice) => Navigator.of(context).pop(choice);
    return AlertDialog(
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.rentalCancelOnInvoice(invoiceNumber), key: const ValueKey('rental-cancel-notice')),
          if (mayCredit) ...[
            const SizedBox(height: AppSpacing.md),
            Text(l10n.rentalCancelCreditHint),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('rental-cancel-keep'),
          onPressed: () => choose(InvoicedCancelChoice.keep),
          child: Text(l10n.myReservationsKeep),
        ),
        TextButton(
          key: const ValueKey('rental-cancel-confirm'),
          onPressed: () => choose(InvoicedCancelChoice.cancel),
          child: Text(l10n.planCancelReservationButton),
        ),
        if (mayCredit)
          FilledButton(
            key: const ValueKey('rental-cancel-credit'),
            onPressed: () => choose(InvoicedCancelChoice.cancelAndCredit),
            child: Text(l10n.rentalCancelCredit),
          ),
      ],
    );
  }
}
