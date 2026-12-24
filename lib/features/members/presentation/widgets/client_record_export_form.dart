// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The export of a client's record, for the client: the reason, then the file. One open form is one export: a send
// repeated after a lost answer, or after a file that was not saved, asks for the same one again. The form closes only
// when the file was handed out.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/files/file_delivery.dart';
import '../../../../core/files/file_delivery_notice.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/client_record_commands.dart';
import '../../domain/client_record.dart';
import '../../domain/client_record_reads.dart';
import '../../providers/client_record_providers.dart';
import 'client_record_forms.dart';

/// Asks the reason and exports the record of the client [memberId]. [context] and [page] are the tab's: they announce
/// the file once the form is closed.
Future<void> showClientRecordExport(BuildContext context, WidgetRef page, String workspaceId, String memberId) {
  final l10n = context.l10n;
  final attempt = ClientRecordAttempt();
  return showScopedFormSheet(context, (ref) {
    final fields = FormControllers({'clientExportReason': ''});
    return AppFormSheet(
      title: l10n.clientRecordExportOpen,
      submitLabel: l10n.clientRecordExportSubmit,
      submitKey: const ValueKey('client-record-export-send'),
      onDispose: fields.dispose,
      validate: () => {
        if (fields.text('clientExportReason').isEmpty ||
            fields.text('clientExportReason').length > ClientRecordLimits.exportReason)
          'clientExportReason': l10n.clientRecordExportReasonRequired,
      },
      onSubmit: () async {
        final outcome = await ref.read(clientRecordCommandsProvider).export(workspaceId,
            memberId: memberId, reason: fields.text('clientExportReason'), attempt: attempt);
        if (outcome is! CommandDone<ClientRecordExport>) {
          return clientRecordOutcomeText(l10n, outcome, notReached: l10n.clientRecordExportNotReached);
        }
        if (!context.mounted) return null;
        final handedOut = await _deliver(context, page, outcome.value);
        return handedOut ? null : l10n.clientRecordExportNotDelivered;
      },
      builder: (context, _) => [
        Text(l10n.clientRecordExportKept),
        const FormGap(),
        AppTextField(
          key: const ValueKey('client-record-export-reason'),
          controller: fields['clientExportReason'],
          fieldKey: 'clientExportReason',
          label: l10n.clientRecordExportReason,
          maxLines: 3,
          maxLength: ClientRecordLimits.exportReason,
        ),
      ],
    );
  });
}

/// Hands the file of [export] out as the platform can and says what came of it; answers whether it was handed out.
Future<bool> _deliver(BuildContext context, WidgetRef page, ClientRecordExport export) async {
  final delivery = await deliverFile(
    context,
    page,
    bytes: export.bytes(),
    fileName: ClientRecordExport.fileName(page.read(clockProvider).now()),
  );
  final handedOut = fileHandedOut(delivery);
  // a delivery the person closed is said by the form; a failure has a reason of its own to say
  final closed = delivery is DeliveryCancelled;
  if (context.mounted && !closed) {
    announceFileDelivery(context, delivery, retry: () {
      if (context.mounted) unawaited(_deliver(context, page, export));
    });
  }
  return handedOut;
}
