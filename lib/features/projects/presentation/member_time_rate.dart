// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A project where the reader's own hour has no rate: that their time is recorded as not billable there, and the rate itself,
// asked for by whoever invoices the work.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/read_failure_words.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/member_time.dart';
import '../domain/project.dart';
import '../providers/member_time_providers.dart';
import '../providers/project_providers.dart';
import 'project_team_rate.dart';

/// The member who reads, their place on the team, and why neither could be read.
typedef _OwnPlace = ({String? me, ProjectEntry? entry, String? failed});

/// Below a [project] without a rate for the reader: that their time is recorded as not billable. Whoever may put themselves
/// on a project finds the way to the rate beside it.
class MemberTimeUnrated extends ConsumerStatefulWidget {
  const MemberTimeUnrated({super.key, required this.workspaceId, required this.project, required this.onRated});

  final String workspaceId;
  final MemberProject project;

  /// Told once the rate is saved: the line is not true any more.
  final VoidCallback onRated;

  @override
  ConsumerState<MemberTimeUnrated> createState() => _MemberTimeUnratedState();
}

/// Holds whether the rate is being asked for, and why it could not be.
class _MemberTimeUnratedState extends ConsumerState<MemberTimeUnrated> {
  bool _asking = false;
  String? _problem;

  /// Asks for the rate, once however often it is pressed.
  Future<void> _ask() async {
    if (_asking) return;
    setState(() {
      _asking = true;
      _problem = null;
    });
    final (:saved, :problem) = await _setOwnRate(ref, widget.workspaceId, widget.project);
    if (!mounted) return;
    setState(() {
      _asking = false;
      _problem = problem;
    });
    if (saved) widget.onRated();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              l10n.memberTimeNotBillable,
              key: const ValueKey('member-time-not-billable'),
              style: theme.textTheme.bodySmall,
            ),
          ),
          if (_problem case final problem?)
            Text(
              problem,
              key: const ValueKey('member-time-rate-problem'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          if (ref.watch(joinsProjectsProvider))
            TextButton(
              key: const ValueKey('member-time-set-rate'),
              onPressed: _asking ? null : () => unawaited(_ask()),
              child: Text(l10n.projectTeamRateSet),
            ),
        ],
      ),
    );
  }
}

/// Asks for the rate of the reader's own hour on [project], over the one that stands now: whether it was saved, and the
/// problem when it could not be asked for. Left open it is neither.
Future<({bool saved, String? problem})> _setOwnRate(WidgetRef ref, String workspaceId, MemberProject project) async {
  final at = ref.context, l10n = at.l10n;
  final (:me, :entry, :failed) = await guardRead<_OwnPlace>(
    domain: 'projects',
    message: 'the own place on the team was not read',
    read: () => _ownPlace(ref, workspaceId, project.id),
    fallback: (error) => (me: null, entry: null, failed: readFailureWords(l10n, error).text),
  );
  if (failed != null || !at.mounted) return (saved: false, problem: failed);
  if (me == null) return (saved: false, problem: l10n.memberTimeNotTheirs);
  final saved = entry == null
      // somebody took them off the team since: with the rate they are on it again
      ? await openAddMe(at, workspaceId, project, me: me)
      : await openOwnRate(at, workspaceId, entry, project: project.title);
  return (saved: saved, problem: null);
}

/// Reads the place of the reader on the team of [project] anew: the page does not hold it, and a rate may have been set
/// elsewhere.
Future<_OwnPlace> _ownPlace(WidgetRef ref, String workspaceId, String project) async {
  final work = projectWorkProvider((workspaceId: workspaceId, project: project));
  ref.invalidate(work);
  // held while it is read: nothing on the page watches the work of a project
  final held = ref.listenManual(work.future, (_, _) {});
  try {
    final me = (await ref.read(myMemberProvider.future))?.id;
    final book = await held.read();
    final own = book.entries.where((e) => e.kind == ProjectKind.partner && me != null && e.worker == me);
    return (me: me, entry: own.firstOrNull, failed: null);
  } finally {
    held.close();
  }
}
