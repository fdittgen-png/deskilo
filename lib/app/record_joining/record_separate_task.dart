// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Takes the joining of two records back, after asking. What moved goes back; when something of it was used or changed
// since, the two stay joined and the task names it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/app_failure_from.dart';
import '../../core/failure/app_failure.dart';
import '../../core/failure/problem_report.dart';
import '../../core/ids/request_id.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/parties/record_joining.dart';
import '../../core/realtime/saved_to.dart';
import '../../core/ui/adaptive/task_choice.dart';
import '../../core/ui/adaptive/task_surface.dart';
import '../../core/ui/form_kit.dart';
import '../../core/ui/inline_banner.dart';
import 'record_join_words.dart';
import 'record_joining_providers.dart';

/// Asks whether [joining] is to be taken back and does so; [name] is the record that went. True when the two are separate.
Future<bool> showRecordSeparate(
  BuildContext context, {
  required String workspaceId,
  required RecordJoining joining,
  required String name,
}) async =>
    await showTask<bool>(
      context,
      size: TaskSize.short,
      sessionKey: ('record-separate', workspaceId, joining.id),
      builder: (_) => _RecordSeparateTask(workspaceId: workspaceId, joining: joining, name: name),
    ) ??
    false;

/// The question, and the answer of the server where the two stay joined.
class _RecordSeparateTask extends ConsumerStatefulWidget {
  const _RecordSeparateTask({required this.workspaceId, required this.joining, required this.name});

  final String workspaceId;
  final RecordJoining joining;
  final String name;

  @override
  ConsumerState<_RecordSeparateTask> createState() => _RecordSeparateTaskState();
}

class _RecordSeparateTaskState extends ConsumerState<_RecordSeparateTask> {
  /// One request for every try.
  final _request = newRequestId();
  String? _problem;
  bool _busy = false;

  /// Whether trying again can change nothing.
  bool _settled = false;

  /// Sends the separation and closes the task once it is done.
  Future<void> _send() async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    final answer = await runCommand(
      () => ref
          .read(recordJoiningsProvider)
          .separate(widget.workspaceId, joiningId: widget.joining.id, requestId: _request),
      what: 'records not separated',
    );
    if (!mounted) return;
    if (answer is CommandDone) {
      TaskSession.maybeOf(context)?.completed();
      Navigator.of(context).pop(true);
      return;
    }
    final l10n = context.l10n;
    final refusal = answer is CommandRefused<void> ? recordJoinRefusalOf(answer.refusal) : null;
    setState(() {
      _busy = false;
      _settled = refusal != null && !refusal.stale;
      _problem = switch ((answer, refusal)) {
        (CommandRefused(), null) => causeUnknown(l10n, l10n.recordJoinNotDone),
        (_, null) => l10n.recordJoinNoAnswer,
        (_, final said?) when said.stale => l10n.recordSeparateBusy,
        (_, final said?) when said.reasons.isNotEmpty => recordJoinReasonTexts(l10n, said.reasons).join('\n'),
        (_, final said?) => recordJoinUsedText(l10n, said.used),
      };
    });
    // somebody else may have separated the two: the page behind shows how they are now
    if (_settled) unawaited(savedTo(ref, recordJoinTables));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TaskChoice(
      key: const ValueKey('record-separate'),
      title: l10n.recordSeparate,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.recordSeparateAsk(widget.name)),
          if (_problem case final problem?) ...[
            const FormGap(),
            Semantics(
              liveRegion: true,
              child: InlineBanner(key: const ValueKey('record-separate-problem'), icon: Icons.error_outline, text: problem),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('record-separate-cancel'),
          onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
          child: Text(_settled ? l10n.commonClose : l10n.commonCancel),
        ),
        if (!_settled)
          FilledButton(
            key: const ValueKey('record-separate-confirm'),
            onPressed: _busy ? null : _send,
            child: Text(l10n.recordSeparate),
          ),
      ],
    );
  }
}
