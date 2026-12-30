// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The step before the yes: the owner saves what only the old server knows, or says that they do not need it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/files/file_delivery.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../workspace/domain/business_old_records.dart';
import '../../providers/business_move_providers.dart';
import '../../providers/old_records_providers.dart';
import 'second_factor_sheet.dart';

/// The file of [read] with its two buttons.
class OldRecordsFileStep extends ConsumerStatefulWidget {
  const OldRecordsFileStep(this.of, this.read, {super.key});

  /// The question the step stands under: the file comes from its server and is reported to it, whatever is selected meanwhile.
  final OldRecordsRead of;
  final OldRecords read;

  @override
  ConsumerState<OldRecordsFileStep> createState() => _OldRecordsFileStepState();
}

class _OldRecordsFileStepState extends ConsumerState<OldRecordsFileStep> {
  bool _busy = false;
  String? _problem;

  /// Runs [step] on the read of this moment after the second factor, and shows what went wrong.
  Future<void> _run(Future<String?> Function(OldRecordsRead of) step) async {
    final of = widget.of;
    if (ref.read(moveAsksSecondFactorProvider) && !await SecondFactorSheet.ask(context, ref)) return;
    if (!mounted) return;
    setState(() => _busy = true);
    final l10n = context.l10n;
    String? said;
    final problem = await guardSave(
      domain: 'instance',
      message: 'file of the old records not settled',
      action: () async => said = await step(of),
      problem: (error) => knownRefusalText(l10n, error) ?? l10n.oldRecordsNotDone,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = problem ?? said;
    });
  }

  /// Hands the file out, and tells the server only when the person really has it.
  Future<String?> _save(OldRecordsRead of) async {
    final l10n = context.l10n;
    final commands = ref.read(oldRecordsCommandsProvider);
    final file = await commands.file(of);
    if (!mounted) return null;
    final delivery = await deliverFile(context, ref, bytes: file.bytes, fileName: OldRecordsFile.fileName(ref.read(realClockProvider).now()));
    if (!fileHandedOut(delivery)) return l10n.oldRecordsFileFailed;
    await commands.fileDone(of, file.lines);
    return null;
  }

  /// Tells the server that the owner does not need the file.
  Future<String?> _skip(OldRecordsRead of) async {
    await ref.read(oldRecordsCommandsProvider).fileDone(of, null);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final read = widget.read;
    return Column(
      key: const ValueKey('old-records-file'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        Text(l10n.oldRecordsFile(read.fileLines)),
        Text(
          read.fileReady ? l10n.oldRecordsFileReady : l10n.oldRecordsFileFirst,
          key: ValueKey(read.fileReady ? 'old-records-file-ready' : 'old-records-file-first'),
        ),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            OutlinedButton(
              key: const ValueKey('old-records-file-save'),
              onPressed: _busy ? null : () => _run(_save),
              child: Text(l10n.oldRecordsFileSave),
            ),
            if (!read.fileReady)
              TextButton(
                key: const ValueKey('old-records-file-skip'),
                onPressed: _busy ? null : () => _run(_skip),
                child: Text(l10n.oldRecordsFileSkip),
              ),
          ],
        ),
        if (_problem case final problem?)
          InlineBanner(key: const ValueKey('old-records-file-problem'), icon: Icons.error_outline, text: problem),
      ],
    );
  }
}
