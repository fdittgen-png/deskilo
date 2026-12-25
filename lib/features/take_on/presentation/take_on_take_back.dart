// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way back from a file: the entry in the menu of its page, and the question before anything happens.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/ui/kit/page_more_menu.dart';
import '../../../core/ui/open_modal.dart';
import '../application/take_on_run.dart';
import '../domain/take_on_batch.dart';
import '../domain/take_on_kind.dart';
import '../providers/take_on_providers.dart';
import '../providers/take_on_record_providers.dart';

/// The menu of the page of [batch]. It holds the way back once something of the file is written, for whoever may bring
/// such a file; without it there is no menu.
class TakeOnFileMenu extends ConsumerWidget {
  /// The menu of the file [batch] in the business [workspaceId].
  const TakeOnFileMenu({required this.batch, required this.workspaceId, super.key});

  /// The file.
  final TakeOnBatch batch;

  /// The id of its business.
  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(takeOnRunProvider((workspaceId: workspaceId, batchId: batch.id)));
    final kind = batch.kind;
    final written = progress?.standing?.written ?? 0;
    final may = kind != null && ref.watch(takeOnKindsProvider).contains(kind);
    if (progress == null || !may || written == 0) return const SizedBox.shrink();
    // stopped halfway it goes on with the button of the card
    if (progress.step == TakeOnStep.takingBack && !progress.working) return const SizedBox.shrink();
    return PageMoreMenu(
      key: const ValueKey('take-on-more'),
      enabled: !progress.working,
      entries: [
        PageMoreEntry(
          key: const ValueKey('take-on-take-back'),
          label: context.l10n.takeOnTakeBack,
          onSelected: () => unawaited(_ask(context, ref, kind, written)),
        ),
      ],
    );
  }

  /// Takes the file back when the person says so.
  Future<void> _ask(BuildContext context, WidgetRef ref, TakeOnKind kind, int written) async {
    if (await _askTakeBack(context, kind, written) && context.mounted) await takeFileBack(ref, batch, workspaceId);
  }
}

/// Asks whether a file goes back and says what happens to its [written] records of [kind]. True when the person agrees.
Future<bool> _askTakeBack(BuildContext context, TakeOnKind kind, int written) async =>
    await showAppDialog<bool>(
      context: context,
      builder: (_) => TakeOnBackDialog(kind: kind, written: written),
    ) ??
    false;

/// The question before a file is taken back: what happens to its records, and the two answers.
@visibleForTesting
class TakeOnBackDialog extends StatelessWidget {
  /// The question about [written] records of [kind].
  const TakeOnBackDialog({required this.kind, required this.written, super.key});

  /// What the records are.
  final TakeOnKind kind;

  /// How many the file made.
  final int written;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final shown = appFormatOf(context).number(written);
    return AlertDialog(
      title: Text(l10n.takeOnTakeBackAsk),
      content: Text(switch (kind) {
        TakeOnKind.customers => l10n.takeOnTakeBackCustomers(written, shown),
        TakeOnKind.suppliers => l10n.takeOnTakeBackSuppliers(written, shown),
        TakeOnKind.items => l10n.takeOnTakeBackItems(written, shown),
        TakeOnKind.stock => l10n.takeOnTakeBackStock(written, shown),
      }),
      scrollable: true,
      actions: [
        TextButton(
          key: const ValueKey('take-on-take-back-no'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.takeOnTakeBackNot),
        ),
        FilledButton(
          key: const ValueKey('take-on-take-back-yes'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.takeOnTakeBackDo),
        ),
      ],
    );
  }
}

/// Takes [batch] back, or goes on with it, also when the page is left meanwhile. Then the list of files is read again
/// and the lists of the app that show such records.
Future<void> takeFileBack(WidgetRef ref, TakeOnBatch batch, String workspaceId) async {
  final saves = SavedTables(ref, ['take_on_batches', ...takeOnTablesOf(batch.kind)]);
  await ref.read(takeOnRunProvider((workspaceId: workspaceId, batchId: batch.id)).notifier).takeBack();
  await saves.refresh();
}
