// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question before a disposal: how many records go by which action, which of them for good, what stays, and what no
// disposal reaches.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/client_record_disposal.dart';

/// Asks whether to dispose of [records]; false when the person closes the question.
Future<bool> confirmRecordDisposal(BuildContext context, List<DueRecord> records) async =>
    await showAppDialog<bool>(
      context: context,
      builder: (context) => _DisposalQuestion(records: records),
    ) ??
    false;

/// The dialog of [confirmRecordDisposal].
class _DisposalQuestion extends StatelessWidget {
  const _DisposalQuestion({required this.records});

  final List<DueRecord> records;

  /// How many of the records go by [action].
  int _count(DisposalAction action) => records.where((r) => r.action == action).length;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final anonymise = _count(DisposalAction.anonymise);
    final erase = _count(DisposalAction.erase);
    final archive = _count(DisposalAction.archive);
    final lines = [
      if (anonymise > 0) l10n.recordDisposalConfirmAnonymise(anonymise),
      if (erase > 0) l10n.recordDisposalConfirmErase(erase),
      if (archive > 0) l10n.recordDisposalConfirmArchive(archive),
      if (records.any((r) => r.action.isFinal)) l10n.recordDisposalConfirmFinal,
      if (anonymise > 0) l10n.recordDisposalConfirmLeaves,
      l10n.recordDisposalConfirmStays,
      l10n.recordDisposalNotCovered,
    ];
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.recordDisposalConfirmTitle(records.length)),
      content: Column(
        key: const ValueKey('record-disposal-question'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [for (final line in lines) Text(line)],
      ),
      actions: [
        TextButton(
          key: const ValueKey('record-disposal-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('record-disposal-confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.recordDisposalRun(records.length)),
        ),
      ],
    );
  }
}
