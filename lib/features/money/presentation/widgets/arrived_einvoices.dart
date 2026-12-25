// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Above the inbox: the documents the platform handed over or a person uploaded as a PDF, as long as they are not in it.
// What waits is filed by itself while the inbox is open; what is set aside waits for a person, and what cannot be read
// says why, each with its original.
import 'dart:typed_data';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/files/file_delivery.dart';
import '../../../../core/files/file_delivery_notice.dart';
import '../../../../core/files/file_names.dart';
import '../../../../core/i18n/fact_line.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/einvoice_delivery.dart';
import '../../providers/einvoice_arrival_providers.dart';

/// The sentence of a [reason]: what is wrong with the document and, where a person can do something, what.
String deliveryReasonText(AppLocalizations l10n, DeliveryReason reason) => switch (reason) {
  DeliveryReason.alreadyHere => l10n.eInvoiceArrivedAlreadyHere,
  DeliveryReason.otherCompany => l10n.eInvoiceArrivedOtherCompany,
  DeliveryReason.tooLarge => l10n.eInvoiceArrivedTooLarge,
  DeliveryReason.empty => l10n.eInvoiceArrivedEmpty,
  DeliveryReason.notAvailable => l10n.eInvoiceArrivedNotAvailable,
  DeliveryReason.notDelivered => l10n.eInvoiceArrivedNotDelivered,
  DeliveryReason.unknownType => l10n.eInvoiceArrivedUnknownType,
  DeliveryReason.noData => l10n.eInvoiceArrivedNoData,
  DeliveryReason.notProcessed => l10n.eInvoiceArrivedNotProcessed,
  DeliveryReason.encoding => l10n.eInvoiceArrivedEncoding,
  DeliveryReason.totalsDiffer => l10n.eInvoiceArrivedTotalsDiffer,
  DeliveryReason.notXml => l10n.eInvoiceArrivedNotXml,
  DeliveryReason.unsupportedRoot => l10n.eInvoiceArrivedUnsupportedRoot,
  DeliveryReason.missingField => l10n.eInvoiceArrivedMissingField,
  DeliveryReason.unknownCurrency => l10n.eInvoiceInboxUnknownCurrency,
  DeliveryReason.tooManyDecimals => l10n.eInvoiceArrivedTooManyDecimals,
  DeliveryReason.unknown => l10n.eInvoiceArrivedOtherReason,
};

/// The arrived documents of the business [workspaceId] that are not in its inbox; nothing while there is none.
class ArrivedEInvoices extends ConsumerWidget {
  const ArrivedEInvoices({required this.workspaceId, super.key});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // watching it is what files the waiting documents, once per opening
    final filing = ref.watch(eInvoiceArrivalsFiledProvider(workspaceId)).isLoading;
    return switch (ref.watch(eInvoiceDeliveriesProvider(workspaceId))) {
      AsyncData(:final value) when value.isEmpty => const SizedBox.shrink(),
      AsyncData(:final value) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Column(
          key: const ValueKey('arrived-einvoices'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(l10n.eInvoiceArrivedTitle, style: Theme.of(context).textTheme.titleSmall),
            ),
            for (final d in value) _ArrivedTile(workspaceId: workspaceId, delivery: d, filing: filing),
          ],
        ),
      ),
      AsyncError(:final error) => ReadFailureBanner(
        key: const ValueKey('arrived-einvoices-failed'),
        error: error,
        onRetry: () => ref.invalidate(eInvoiceDeliveriesProvider(workspaceId)),
      ),
      _ => const SizedBox.shrink(),
    };
  }
}

/// One arrived document: its file, its day, how it stands, and what a person can do with it.
class _ArrivedTile extends ConsumerWidget {
  const _ArrivedTile({required this.workspaceId, required this.delivery, required this.filing});

  final String workspaceId;
  final EInvoiceDelivery delivery;

  /// Whether the waiting documents are being read right now.
  final bool filing;

  /// What the saved original is called: what it is, the day it arrived and the first part of its id. The name the sender
  /// chose is only shown, never used: a name and an ending from outside have no say on somebody's device.
  String _savedName(BuildContext context, DeliveryFileKind kind) {
    final stem = [
      context.l10n.eInvoiceArrivedFileStem,
      if (delivery.arrivedAt case final at?) isoDay(appFormatOf(context).wall(at)),
      delivery.id.split('-').first,
    ].join(' ');
    return '${safeFileSlug(stem)}.${kind.ending}';
  }

  /// Saves the original on the device, its content as it came.
  Future<void> _save(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    EInvoiceDeliveryFile? file;
    await runGuarded(
      context,
      domain: 'money',
      message: 'arrived e-invoice original not fetched',
      errorText: l10n.eInvoiceArrivedOpenFailed,
      action: () async => file = await ref.read(eInvoiceArrivalsCommandProvider).original(delivery.id),
    );
    final Uint8List? bytes = file?.bytes;
    final kind = file?.kind;
    if (kind == null || !context.mounted) return;
    if (bytes == null) {
      AppSnack.error(context, l10n.eInvoiceArrivedOpenFailed);
      return;
    }
    final fileName = _savedName(context, kind);

    /// Hands the file over, and once more where the person asks for it after a failure.
    Future<void> deliver() async {
      final done = await deliverFile(context, ref, bytes: bytes, fileName: fileName);
      if (context.mounted) announceFileDelivery(context, done, retry: deliver);
    }

    await deliver();
  }

  /// Files a document that was set aside, after a question.
  Future<void> _fileAllTheSame(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final sure = await showAppDialog<bool>(
      context: context,
      builder: (_) => const ArrivedAllTheSameDialog(),
    );
    if (sure != true || !context.mounted) return;
    DeliveryOutcome? outcome;
    await runGuarded(
      context,
      domain: 'money',
      message: 'arrived e-invoice not filed all the same',
      errorText: l10n.eInvoiceArrivedNotFiled,
      action: () async => outcome = await ref.read(eInvoiceArrivalsCommandProvider).fileAllTheSame(delivery.id),
    );
    if (!context.mounted) return;
    refreshArrivedEInvoices(ref.invalidate, workspaceId);
    switch (outcome) {
      case (state: DeliveryState.filed, reason: _):
        AppSnack.success(context, l10n.eInvoiceArrivedFiled);
      case (state: _, :final reason?):
        AppSnack.error(context, deliveryReasonText(l10n, reason));
      case _:
    }
  }

  /// How the document stands, in words.
  String _said(AppLocalizations l10n, {required bool mayFile}) => switch (delivery.reason) {
    final reason? => deliveryReasonText(l10n, reason),
    null when delivery.state != DeliveryState.waiting => l10n.eInvoiceArrivedOtherReason,
    null when !mayFile => l10n.eInvoiceArrivedWaitingForOthers,
    null when filing => l10n.eInvoiceArrivedReading,
    null => l10n.eInvoiceArrivedWaiting,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final mayFile = ref.watch(mayFileArrivedEInvoicesProvider);
    return Column(
      key: ValueKey('arrived-${delivery.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(delivery.fileName.isEmpty ? l10n.eInvoiceArrivedNoName : delivery.fileName),
          subtitle: Text(
            factLine(l10n, [
              if (delivery.arrivedAt case final at?) appFormatOf(context).dateTime(at),
              _said(l10n, mayFile: mayFile),
            ]),
          ),
        ),
        // under the text, not beside it: on a phone the sentence needs the whole width
        Wrap(
          children: [
            if (delivery.hasFile)
              TextButton(
                key: ValueKey('arrived-save-${delivery.id}'),
                onPressed: () => _save(context, ref),
                child: Text(l10n.eInvoiceArrivedOpen),
              ),
            if (mayFile && delivery.state == DeliveryState.setAside)
              TextButton(
                key: ValueKey('arrived-all-the-same-${delivery.id}'),
                onPressed: () => _fileAllTheSame(context, ref),
                child: Text(l10n.eInvoiceArrivedAllTheSame),
              ),
          ],
        ),
      ],
    );
  }
}

/// The question before a document that was set aside goes into the inbox.
@visibleForTesting
class ArrivedAllTheSameDialog extends StatelessWidget {
  const ArrivedAllTheSameDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.eInvoiceArrivedAllTheSame),
      content: Text(l10n.eInvoiceArrivedAllTheSameAsk),
      actions: [
        TextButton(
          key: const ValueKey('arrived-all-the-same-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('arrived-all-the-same-confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.eInvoiceArrivedAllTheSame),
        ),
      ],
    );
  }
}
