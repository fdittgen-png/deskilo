// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The export of a client's record, for the client: the reason, then the file. One open form is one export: a send
// repeated after a lost answer, or after a file that was not saved, asks for the same one again. The form closes only
// when the file was handed out.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/files/file_delivery.dart';
import '../../../../core/files/file_delivery_notice.dart';
import '../../../../core/files/file_saver.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/client_record_commands.dart';
import '../../domain/client_record.dart';
import '../../domain/client_record_reads.dart';
import '../../providers/client_record_providers.dart';
import 'client_record_forms.dart';

/// Asks the reason and exports the record of the client [memberId]; closes when the file was handed out.
Future<void> showClientRecordExport(BuildContext context, String workspaceId, String memberId) {
  final l10n = context.l10n;
  final attempt = ClientRecordAttempt();
  return showScopedFormSheet(context, (ref) {
    final fields = FormControllers({'clientExportReason': ''});
    return AppFormSheet(
      title: l10n.clientRecordExportOpen,
      submitLabel: l10n.calendarDeskExport,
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
        if (!ref.context.mounted) return null;
        final bytes = outcome.value.bytes();
        final fileName = ClientRecordExport.fileName(ref.read(clockProvider).now());
        // read before the form closes: a browser may ask for the same file once more after that
        final save = ref.read(typedFileSaverProvider);
        final delivery = await deliverFile(ref.context, ref, bytes: bytes, fileName: fileName);
        if (!ref.context.mounted) return null;
        // a delivery the person closed is said by the form; anything else has words of its own
        if (delivery is! DeliveryCancelled) {
          announceFileDelivery(ref.context, delivery, retry: () => unawaited(save(bytes: bytes, fileName: fileName)));
        }
        return fileHandedOut(delivery) ? null : l10n.clientRecordExportNotDelivered;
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
