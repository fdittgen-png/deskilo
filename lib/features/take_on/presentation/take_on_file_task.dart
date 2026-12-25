// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Check this file": what was read from a chosen file, or why it cannot be read, and the button that hands it over.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/failure/problem_report.dart';
import '../../../core/files/file_delivery.dart';
import '../../../core/files/file_delivery_notice.dart';
import '../../../core/files/file_saver.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/adaptive/task_choice.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/kit/kit_action_button.dart';
import '../application/take_on_choice.dart';
import '../domain/take_on_failure.dart';
import '../domain/take_on_file.dart';
import '../domain/take_on_kind.dart';
import '../providers/take_on_providers.dart';
import 'take_on_problem_text.dart';
import 'take_on_template_button.dart';
import 'take_on_texts.dart';

/// Shows what was read from the chosen file [first] and hands it over when the person says so; [chooseOther] lets the
/// person choose another one. Answers the id of the file on the server, or null when the person left without it.
Future<String?> showTakeOnFileTask(
  BuildContext context, {
  required TakeOnKind kind,
  required String workspaceId,
  required TakeOnChoice first,
  required Future<TakeOnChoice?> Function() chooseOther,
}) => showTask<String>(
  context,
  size: TaskSize.short,
  // a file dropped on another card while the task is open opens no second one
  sessionKey: ('take-on-file', workspaceId),
  builder: (_) => TakeOnFileTask(kind: kind, workspaceId: workspaceId, first: first, chooseOther: chooseOther),
);

/// The body of the task about a chosen file.
@visibleForTesting
class TakeOnFileTask extends ConsumerStatefulWidget {
  /// The task about [first], a file with lines of [kind] for the business [workspaceId].
  const TakeOnFileTask({
    required this.kind,
    required this.workspaceId,
    required this.first,
    required this.chooseOther,
    super.key,
  });

  /// What the lines of the file are.
  final TakeOnKind kind;

  /// The id of the business.
  final String workspaceId;

  /// The file the task opens with.
  final TakeOnChoice first;

  /// Lets the person choose another file; null when none was chosen.
  final Future<TakeOnChoice?> Function() chooseOther;

  @override
  ConsumerState<TakeOnFileTask> createState() => _TakeOnFileTaskState();
}

class _TakeOnFileTaskState extends ConsumerState<TakeOnFileTask> {
  late TakeOnChoice _choice = widget.first;

  /// Whether the file is on its way: nobody leaves the task by accident then.
  bool _sending = false;

  /// Why handing over stopped, or null.
  String? _stopped;

  /// What became of the template that was asked for here, or null.
  FileDelivery? _template;

  /// Puts another file in the place of this one. The one that is shown stays when none is chosen.
  Future<void> _chooseOther() async {
    final next = await widget.chooseOther();
    if (next == null || !mounted) return;
    setState(() {
      _choice = next;
      _stopped = null;
      _template = null;
    });
  }

  /// Hands [file] over and closes the task with its id, or says why that stopped: the same button tries again.
  Future<void> _handOver(TakeOnFile file) async {
    final l10n = context.l10n;
    final number = appFormatOf(context).number;
    final command = ref.read(takeOnHandOverProvider);
    setState(() {
      _sending = true;
      _stopped = null;
    });
    String? id;
    final stopped = await guardSave(
      domain: 'take_on',
      message: 'the file was not handed over',
      action: () async => id = await command.handOver(widget.workspaceId, file),
      saves: SavedTables(ref, const ['take_on_batches']),
      problem: (error) => switch (error) {
        final TakeOnFailure failure => takeOnFailureText(l10n, failure, number),
        _ => guardedFailureText(l10n, error, otherwise: causeUnknown(l10n, l10n.kitCommitFailed)),
      },
    );
    if (!mounted) return;
    if (stopped == null) return Navigator.of(context).pop(id);
    setState(() {
      _sending = false;
      _stopped = stopped;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final choice = _choice;
    final other = KitActionButton(
      key: const ValueKey('take-on-choose-other'),
      label: l10n.takeOnChooseOther,
      tonal: choice is TakeOnChoiceRead,
      showProgress: false,
      onPressed: _sending ? null : _chooseOther,
    );
    return PopScope(
      canPop: !_sending,
      child: TaskChoice(
        title: l10n.takeOnCheckTitle,
        content: Column(
          key: const ValueKey('take-on-file-task'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(choice.name, style: theme.textTheme.titleSmall),
            ...switch (choice) {
              TakeOnChoiceRead(:final file) => _read(file),
              TakeOnChoiceRefused(:final problem) => [
                for (final said in takeOnProblemText(l10n, problem, appFormatOf(context).number)) _Said(said),
              ],
              TakeOnChoiceUnreadable() => [_Said((text: l10n.fileReadRefusedUnreadable, about: const []))],
            },
            if (_stopped case final stopped?) _Outcome(stopped, key: const ValueKey('take-on-stopped'), failed: true),
            if (_template case final delivery?)
              if (fileDeliveryText(l10n, delivery) case final said?)
                _Outcome(
                  said,
                  key: const ValueKey('take-on-template-said'),
                  failed: switch (delivery) {
                    LocalSave(outcome: SaveFailed()) || DeliveryFailed() => true,
                    _ => false,
                  },
                ),
          ],
        ),
        actions: switch (choice) {
          TakeOnChoiceRead(:final file) => [
            other,
            KitActionButton(
              key: const ValueKey('take-on-check'),
              label: l10n.takeOnCheckLines(file.lines.length, appFormatOf(context).number(file.lines.length)),
              busy: _sending,
              onPressed: () => _handOver(file),
            ),
          ],
          _ => [
            TakeOnTemplateButton(
              kind: widget.kind,
              workspaceId: widget.workspaceId,
              onDelivered: (delivery) => setState(() => _template = delivery),
            ),
            other,
          ],
        },
      ),
    );
  }

  /// What was read: how many lines of which kind, and below it what the person should know about the file.
  List<Widget> _read(TakeOnFile file) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final format = appFormatOf(context);
    final lines = l10n.takeOnReadLines(file.lines.length, format.number(file.lines.length));
    return [
      Text(l10n.commaPair(takeOnKindText(l10n, file.kind), lines), style: theme.textTheme.bodyLarge),
      for (final note in takeOnFileNotes(l10n, file, locale: format.locale, number: format.number))
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 20, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Text(note)),
            ],
          ),
        ),
    ];
  }
}

/// What became of something the person asked for in the task, read out when it comes; in the error colour when it
/// [failed].
class _Outcome extends StatelessWidget {
  const _Outcome(this.text, {required this.failed, super.key});

  final String text;
  final bool failed;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Text(text, style: failed ? TextStyle(color: Theme.of(context).colorScheme.error) : null),
    ),
  );
}

/// One sentence about a file that cannot be read, with the cells, columns or sheets it is about below it.
class _Said extends StatelessWidget {
  const _Said(this.said);

  final TakeOnSaid said;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(said.text),
        for (final about in said.about)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: AppSpacing.md, top: AppSpacing.xs),
            child: Text(about, style: Theme.of(context).textTheme.bodyMedium),
          ),
      ],
    ),
  );
}
