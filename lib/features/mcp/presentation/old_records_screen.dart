// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page on which the owner of a business that moved decides about its old records on this server: what goes, what stays, the file of
// what only this server knows, then yes or no. Nothing goes without the yes, and the yes can be taken back until the day it names.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/loading_view.dart';
import '../../workspace/domain/business_old_records.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../providers/business_move_providers.dart';
import '../providers/old_records_providers.dart';
import 'widgets/old_records_file.dart';
import 'widgets/old_records_yes_form.dart';
import 'widgets/second_factor_sheet.dart';

/// The question about the old records of the selected business, for its owner alone.
class OldRecordsScreen extends ConsumerWidget {
  const OldRecordsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final id = ref.watch(currentWorkspaceProvider).settled?.id;
    final server = ref.watch(selectedMoveServerProvider);
    return Scaffold(
      appBar: pageBar(context, title: l10n.oldRecordsTitle),
      body: id == null
          ? const LoadingView()
          : AsyncReadBody<OldRecordsRead>(
              value: onlyOf(ref.watch(oldRecordsProvider(id)), server, id),
              onRetry: () => ref.read(oldRecordsCommandsProvider).readAgain(id),
              retryKey: const ValueKey('old-records-retry'),
              refusal: (error) => knownRefusalText(l10n, error),
              data: (read) => SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpacing.md,
                  children: switch (read.value?.state) {
                    null => [Text(l10n.oldRecordsUnknownHere, key: const ValueKey('old-records-unknown'))],
                    OldRecordsState.none => [Text(l10n.oldRecordsNone, key: const ValueKey('old-records-none'))],
                    OldRecordsState.runs => [Text(l10n.oldRecordsGone(read.value!.address), key: const ValueKey('old-records-gone'))],
                    _ => _question(context, read, read.value!),
                  },
                ),
              ),
            ),
    );
  }

  /// Everything the owner has to know, then how far the question is. Every step acts on the read it stands under, [of].
  List<Widget> _question(BuildContext context, OldRecordsRead of, OldRecords read) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              l10n.oldRecordsWhere(read.name, read.address, format.date(read.movedAt!)),
              key: const ValueKey('old-records-where'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          HelpDot(l10n.oldRecordsTitle, anchor: HelpAnchor.workspaceOldRecords),
        ],
      ),
      if (read.copiedAt case final copied?)
        Text(l10n.oldRecordsCopy(format.date(copied), format.number(read.rows), format.number(read.files))),
      Text(l10n.oldRecordsPeople(format.number(read.people)), key: const ValueKey('old-records-people')),
      Text(l10n.oldRecordsGoes),
      Text(l10n.oldRecordsStays),
      if (read.fileLines > 0) OldRecordsFileStep(of, read, key: of.keyOf('file')),
      _Answer(of, read, key: of.keyOf('answer')),
    ];
  }
}

/// How far the question is, with the steps the owner can take now.
class _Answer extends ConsumerStatefulWidget {
  const _Answer(this.of, this.read, {super.key});

  /// The server and the business the answer goes to.
  final OldRecordsRead of;
  final OldRecords read;

  @override
  ConsumerState<_Answer> createState() => _AnswerState();
}

class _AnswerState extends ConsumerState<_Answer> {
  bool _sending = false;

  /// Opens the form of the yes, which asks for the name and the second factor. It keeps the read it was opened on.
  Future<void> _yes() {
    final (of, business) = (widget.of, widget.read.name);
    return showTask<bool>(context, size: TaskSize.standard, builder: (_) => OldRecordsYesForm(of, business: business));
  }

  /// Sends the no, with the second factor, and says when the question comes again.
  Future<void> _no() async {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final of = widget.of;
    if (ref.read(moveAsksSecondFactorProvider) && !await SecondFactorSheet.ask(context, ref)) return;
    if (!mounted) return;
    setState(() => _sending = true);
    DateTime? again;
    final problem = await guardSave(
      domain: 'instance',
      message: 'no to the deletion of old records not sent',
      action: () async => again = await ref.read(oldRecordsCommandsProvider).no(of),
      problem: (error) => knownRefusalText(l10n, error) ?? l10n.oldRecordsNotDone,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (problem != null) return AppSnack.error(context, problem);
    if (again case final again?) AppSnack.success(context, l10n.oldRecordsKept(format.date(again)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final read = widget.read;
    final asks = read.state == OldRecordsState.asks;
    return Column(
      key: ValueKey('old-records-${read.state.name}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        Text(switch (read.state) {
          OldRecordsState.asks => l10n.oldRecordsAsk,
          OldRecordsState.agreed => l10n.oldRecordsAgreed(format.date(read.goesAt!)),
          _ => l10n.oldRecordsWaits(format.date(read.asksAt!)),
        }, style: Theme.of(context).textTheme.titleMedium),
        if (asks) ...[
          Text(l10n.oldRecordsHere(read.name, shownServerName(ref, widget.of)), key: const ValueKey('old-records-here')),
          FilledButton(
            key: const ValueKey('old-records-yes'),
            onPressed: _sending || !read.fileReady ? null : _yes,
            child: Text(l10n.oldRecordsYes),
          ),
        ],
        if (asks || read.state == OldRecordsState.agreed)
          OutlinedButton(
            key: const ValueKey('old-records-no'),
            onPressed: _sending ? null : _no,
            child: Text(asks ? l10n.oldRecordsNo : l10n.oldRecordsBack),
          ),
      ],
    );
  }
}
