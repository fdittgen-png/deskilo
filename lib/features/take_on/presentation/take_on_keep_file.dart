// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The files a person keeps of one file: the refused lines with their reasons, and the old numbers beside the new ones.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/file_delivery.dart';
import '../../../core/files/file_delivery_notice.dart';
import '../../../core/files/file_names.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/kit/kit_action_button.dart';
import '../../../l10n/app_localizations.dart';
import '../../stock/providers/workspace_units_providers.dart';
import '../domain/take_on_batch.dart';
import '../domain/take_on_failure.dart';
import '../domain/take_on_kind.dart';
import '../domain/take_on_workbook.dart';
import '../providers/take_on_providers.dart';
import '../providers/take_on_record_providers.dart';
import 'take_on_problem_text.dart';
import 'take_on_texts.dart';

/// A workbook of the feature on its way to the person: the template, the refused lines, the numbers.
class TakeOnKeptFile {
  /// The workbook [bytes] under [name], which needs no ending.
  const TakeOnKeptFile(this.name, this.bytes);

  /// What the file is called.
  final String name;

  /// The workbook.
  final List<int> bytes;

  /// Saves the file and says what became of it: to [told], or in the usual notice.
  Future<void> deliver(BuildContext context, WidgetRef ref, {void Function(FileDelivery delivery)? told}) async {
    if (!context.mounted) return;
    final delivery = await deliverFile(
      context,
      ref,
      bytes: Uint8List.fromList(bytes),
      fileName: '${safeFileSlug(name)}.xlsx',
    );
    if (!context.mounted) return;
    told == null ? announceFileDelivery(context, delivery, retry: () => deliver(context, ref)) : told(delivery);
  }
}

/// The buttons for the files to keep of [batch], below the next step.
class TakeOnKeepButtons extends ConsumerWidget {
  /// The buttons for [batch], which brings [kind].
  const TakeOnKeepButtons({
    required this.batch,
    required this.kind,
    required this.workspaceId,
    required this.refused,
    required this.numbers,
    super.key,
  });

  /// The file.
  final TakeOnBatch batch;

  /// What its lines are.
  final TakeOnKind kind;

  /// The id of its business.
  final String workspaceId;

  /// Whether there are refused lines to save.
  final bool refused;

  /// Whether there are old and new numbers to save.
  final bool numbers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final file = batch.fileName.replaceFirst(RegExp(r'\.[A-Za-z0-9]{1,5}$'), '');
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        if (refused)
          KitActionButton(
            key: const ValueKey('take-on-save-refused'),
            label: l10n.takeOnSaveRefused,
            tonal: true,
            onPressed: () => _save(context, ref, l10n.takeOnRefusedFileName(file), _refusedFile),
          ),
        if (numbers)
          KitActionButton(
            key: const ValueKey('take-on-save-numbers'),
            label: l10n.takeOnSaveNumbers,
            tonal: true,
            onPressed: () => _save(context, ref, l10n.takeOnNumbersFileName(file), _numbersFile),
          ),
      ],
    );
  }

  /// Makes a file with [make] and saves it as [name]. When what it is made of cannot be read, that is said and nothing
  /// is saved.
  Future<void> _save(
    BuildContext context,
    WidgetRef ref,
    String name,
    Future<List<int>> Function(WidgetRef ref, AppLocalizations l10n, TakeOnFileWords words) make,
  ) async {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    await runGuarded(
      context,
      domain: 'take_on',
      message: 'a file to keep was not saved',
      errorText: l10n.takeOnKeepFailed,
      action: () async {
        final units = await pickableUnitsOf(ref, workspaceId);
        final columns = await takeOnWords(l10n, locale: format.locale, units: units);
        if (!context.mounted) return;
        final List<int> bytes;
        try {
          bytes = await make(ref, l10n, takeOnFileWords(l10n, kind, columns));
        } on TakeOnFailure catch (failure, stack) {
          TraceLogger.instance.warn('take_on', 'a file to keep was not made', error: failure, stackTrace: stack);
          if (context.mounted) AppSnack.error(context, takeOnFailureText(l10n, failure, format.number));
          return;
        }
        if (context.mounted) await TakeOnKeptFile(name, bytes).deliver(context, ref);
      },
    );
  }

  /// The refused lines in the shape of the template, with the reasons.
  Future<List<int>> _refusedFile(WidgetRef ref, AppLocalizations l10n, TakeOnFileWords words) => ref
      .read(takeOnKeepProvider)
      .refused(workspaceId, batch.id, kind, words, reasonOf: (refusal) => takeOnReasonText(l10n, refusal));

  /// The number of every line in the old system beside the one its record has here.
  Future<List<int>> _numbersFile(WidgetRef ref, AppLocalizations l10n, TakeOnFileWords words) async {
    final again = SavedTables(ref, takeOnTablesOf(kind));
    // Listened to until the answer is there: nobody else looks at these lists, and a read nobody looks at is dropped.
    final reading = ref.listenManual(
      takeOnRecordsProvider((workspaceId: workspaceId, kind: kind, numbered: true)).future,
      (_, _) {},
    );
    final keep = ref.read(takeOnKeepProvider);
    try {
      return await keep.numbers(workspaceId, batch.id, kind, words, records: reading.read());
    } on TakeOnFailure {
      // a list the page looks at as well keeps its failure: it is read again, so that the next try can succeed
      await again.refresh();
      rethrow;
    } finally {
      reading.close();
    }
  }
}
