// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Joins the record whose page is open with another one of the same person or company: the other is chosen, both are shown
// side by side, and the joining is sent as it was read. When a record changed since, both are read again first.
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
import '../../core/state/keeps_shown_people.dart';
import '../../core/state/settled_value.dart';
import '../../core/ui/adaptive/task_choice.dart';
import '../../core/ui/adaptive/task_surface.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/form_kit.dart';
import '../../core/ui/inline_banner.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'record_join_choice.dart';
import 'record_join_compare.dart';
import 'record_join_words.dart';
import 'record_joining_providers.dart';

/// A joining that was done, with both records as the page named them.
typedef RecordJoinDone = ({RecordJoined joined, String stays, String goes});

/// Asks which record is also [name], whose record is [id], and joins the two; null when nothing was joined.
Future<RecordJoinDone?> showRecordJoin(
  BuildContext context, {
  required String workspaceId,
  required String id,
  required String name,
}) => showTask<RecordJoinDone>(
  context,
  size: TaskSize.review,
  sessionKey: ('record-join', workspaceId, id),
  builder: (_) => _RecordJoinTask(workspaceId: workspaceId, id: id, name: name),
);

/// The task, first the choice of the other record, then the comparison.
class _RecordJoinTask extends ConsumerStatefulWidget {
  const _RecordJoinTask({required this.workspaceId, required this.id, required this.name});

  final String workspaceId;
  final String id;
  final String name;

  @override
  ConsumerState<_RecordJoinTask> createState() => _RecordJoinTaskState();
}

class _RecordJoinTaskState extends ConsumerState<_RecordJoinTask> {
  /// Keeps the request of one joining, as it was read, over its tries.
  final _intent = SameIntent();

  /// The other record; null while it is being chosen.
  String? _other;

  /// The record chosen to stay; null while the proposal stands.
  String? _stays;
  String? _problem;
  bool _busy = false;

  /// Both records by their id, as the texts name them.
  Map<String, String> _tags(RecordJoinPreview read) {
    final named = ref.watch(memberNamesProvider).shownRead(keep: ref.watch(keepsShownPeopleProvider));
    final names = named.settled ?? const <String, String>{}; // empty-ok: the number names the record without it
    return {
      for (final id in [read.one, read.other])
        id: recordTag(context.l10n, id == widget.id ? widget.name : names[id] ?? '', read.numbers[id]),
    };
  }

  /// Sends the joining in which [stays] stays, as [read] says it.
  Future<void> _send(RecordJoinPreview read, String stays, Map<String, String> tags) async {
    final goes = read.going(stays);
    final revision = read.staying(stays).revision;
    setState(() {
      _busy = true;
      _problem = null;
    });
    final answer = await runCommand(
      () => ref.read(recordJoiningsProvider).join(
        widget.workspaceId,
        stays: stays,
        goes: goes,
        revision: revision,
        requestId: _intent.idFor('$stays|$goes|$revision'),
      ),
      what: 'records not joined',
    );
    if (!mounted) return;
    if (answer case CommandDone(:final value)) {
      TaskSession.maybeOf(context)?.completed();
      Navigator.of(context).pop((joined: value, stays: tags[stays]!, goes: tags[goes]!));
      return;
    }
    final l10n = context.l10n;
    final refusal = answer is CommandRefused<RecordJoined> ? recordJoinRefusalOf(answer.refusal) : null;
    setState(() {
      _busy = false;
      _stays = stays;
      _problem = switch (answer) {
        CommandRefused() when refusal == null => causeUnknown(l10n, l10n.recordJoinNotDone),
        CommandRefused() when refusal!.stale => l10n.recordJoinChanged,
        CommandRefused() => recordJoinReasonTexts(l10n, refusal!.reasons).join('\n'),
        CommandDone() || CommandHeld() || CommandUnreached() => l10n.recordJoinNoAnswer,
      };
    });
    // the page shows the two as they are now, with the reasons of now
    if (refusal != null) unawaited(savedTo(ref, const [recordJoiningsTable]));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final other = _other;
    if (other == null) {
      return TaskChoice(
        key: const ValueKey('record-join-choose'),
        title: l10n.recordJoinChooseTitle(widget.name),
        content: RecordJoinChoices(
          workspaceId: widget.workspaceId,
          id: widget.id,
          name: widget.name,
          onChosen: (id) => setState(() => _other = id),
        ),
        actions: [_cancel()],
      );
    }
    final pair = recordJoinPreviewProvider((workspaceId: widget.workspaceId, one: widget.id, other: other));
    final value = ref.watch(pair);
    final read = value.settled;
    final stays = read == null ? null : _stays ?? read.preselected;
    final tags = read == null ? const <String, String>{} : _tags(read);
    final free = read != null && !_busy && value.isCurrent && read.staying(stays!).refused.isEmpty;
    return TaskChoice(
      key: const ValueKey('record-join-compare'),
      title: l10n.recordJoinTitle,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AsyncReadBody<RecordJoinPreview>.part(
            value: value.settledRead,
            retryKey: const ValueKey('record-join-read-again'),
            onRetry: () => ref.invalidate(pair),
            data: (shown) => RecordJoinCompare(
              preview: shown,
              tags: _tags(shown),
              stays: _stays ?? shown.preselected,
              onStays: _busy ? null : (id) => setState(() => _stays = id),
            ),
          ),
          if (_problem case final problem?) ...[
            const FormGap(),
            Semantics(
              liveRegion: true,
              child: InlineBanner(key: const ValueKey('record-join-problem'), icon: Icons.error_outline, text: problem),
            ),
          ],
        ],
      ),
      actions: [
        _cancel(),
        TextButton(
          key: const ValueKey('record-join-choose-other'),
          onPressed: _busy ? null : () => setState(() => _other = _stays = _problem = null),
          child: Text(l10n.recordJoinChooseOther),
        ),
        FilledButton(
          key: const ValueKey('record-join-confirm'),
          onPressed: free ? () => _send(read, stays, tags) : null,
          child: Text(l10n.recordJoinDo),
        ),
      ],
    );
  }

  /// Leaves the task without joining anything.
  Widget _cancel() => TextButton(
    key: const ValueKey('record-join-cancel'),
    onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
    child: Text(context.l10n.commonCancel),
  );
}
