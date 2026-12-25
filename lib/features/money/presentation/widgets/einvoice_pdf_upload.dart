// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A supplier's invoice as a PDF, uploaded into the inbox by hand: it is sent, filed when it can be, and the person reads
// what became of it.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/einvoice_delivery.dart';
import '../../providers/einvoice_arrival_providers.dart';
import 'arrived_einvoices.dart';

/// The bytes of a megabyte, as the limit is said to a person.
const int _megabyte = 1024 * 1024;

/// The sentence of a [refusal]: what is wrong and, where a person can do something, what.
@visibleForTesting
String uploadRefusalText(AppLocalizations l10n, EInvoiceUploadRefusal refusal) => switch (refusal) {
  EInvoiceUploadRefusal.notAPdf => l10n.eInvoiceUploadNotAPdf,
  EInvoiceUploadRefusal.tooLarge => l10n.eInvoiceUploadTooLarge(eInvoiceUploadMaxBytes ~/ _megabyte),
  EInvoiceUploadRefusal.notProcessed => l10n.eInvoiceUploadNotProcessed,
  EInvoiceUploadRefusal.notAllowed => l10n.eInvoiceUploadNotAllowed,
  EInvoiceUploadRefusal.featureOff => l10n.eInvoiceUploadFeatureOff,
  EInvoiceUploadRefusal.uploadFailed => l10n.eInvoiceUploadFailed,
  EInvoiceUploadRefusal.notYet => l10n.eInvoiceUploadNotYet,
};

/// One PDF on its way into the inbox of the business [workspaceId], as its page sends it.
class EInvoicePdfUpload {
  const EInvoicePdfUpload({required this.workspaceId, required this.fileName, required this.bytes});

  /// The business the page showed when the file was chosen.
  final String workspaceId;
  final String fileName;
  final Uint8List bytes;

  /// Sends the PDF and says what became of it. The rights are asked now, not when the page was opened. An answer that comes
  /// after the page went, or shows another business, is not said there.
  Future<void> send(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    if (!ref.read(mayFileArrivedEInvoicesProvider)) {
      AppSnack.error(context, uploadRefusalText(l10n, EInvoiceUploadRefusal.notAllowed));
      return;
    }
    final arrivals = ref.read(eInvoiceArrivalsCommandProvider);
    // the lists are read again also when the page was left meanwhile: "What needs you" counts them
    final container = ProviderScope.containerOf(context, listen: false);
    final running = ref.read(eInvoiceUploadRunningProvider(workspaceId).notifier)..start();
    EInvoiceUploadAnswer? answer;
    await runGuarded(
      context,
      domain: 'money',
      message: 'supplier e-invoice upload failed',
      errorText: l10n.eInvoiceUploadFailed,
      action: () async => answer = await arrivals.upload(workspaceId, fileName: fileName, bytes: bytes),
    );
    running.end();
    final said = answer;
    if (said is EInvoiceUploadStored) refreshArrivedEInvoices(container.invalidate, workspaceId);
    if (said == null || !context.mounted) return;
    switch (said) {
      case EInvoiceUploadRefused(:final refusal):
        AppSnack.error(
          context,
          uploadRefusalText(l10n, refusal),
          // the word on the latest file, not after the one before it
          replace: true,
          action: refusal == EInvoiceUploadRefusal.notProcessed
              ? SnackBarAction(
                  key: const ValueKey('inbox-upload-again'),
                  label: l10n.eInvoiceUploadSendAgain,
                  onPressed: () {
                    if (!context.mounted) return;
                    unawaited(send(context, ref));
                  },
                )
              : null,
        );
      case EInvoiceUploadStored(:final outcome):
        _sayOutcome(context, l10n, outcome);
    }
  }
}

/// Says how the uploaded document stands now, in place of what was said about the one before.
void _sayOutcome(BuildContext context, AppLocalizations l10n, DeliveryOutcome outcome) {
  switch (outcome) {
    case (state: DeliveryState.filed, reason: DeliveryReason.alreadyHere):
      AppSnack.info(context, l10n.refusalInboxAlreadyHere, replace: true);
    case (state: DeliveryState.filed, reason: _):
      AppSnack.success(context, l10n.eInvoiceUploadToDecide, replace: true);
    case (state: _, :final reason?):
      AppSnack.info(context, deliveryReasonText(l10n, reason), replace: true);
    case (state: DeliveryState.waiting, reason: null):
      AppSnack.info(context, l10n.eInvoiceArrivedWaiting, replace: true);
    case _:
      AppSnack.info(context, l10n.eInvoiceArrivedOtherReason, replace: true);
  }
}
