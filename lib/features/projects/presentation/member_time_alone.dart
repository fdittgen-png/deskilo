// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way onto a project from the page Time, for whoever invoices the work and has no project to record time on: their open
// projects with Add me, or a new one. They need nobody else for it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/empty_state.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/member_time.dart';
import '../domain/project.dart';
import '../domain/project_rules.dart';
import '../providers/project_providers.dart';
import 'project_editor.dart';
import 'project_team_rate.dart';
import 'project_words.dart';

/// The open projects of a business the reader can put themselves on, or the way to a first one.
class MemberTimeAlone extends ConsumerStatefulWidget {
  const MemberTimeAlone({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  ConsumerState<MemberTimeAlone> createState() => _MemberTimeAloneState();
}

class _MemberTimeAloneState extends ConsumerState<MemberTimeAlone> {
  /// Whether a form is open: a second press before it covers the page opens no other, which would add them twice.
  bool _asking = false;

  /// Opens the form of [open], one at a time.
  Future<void> _ask(Future<bool> Function() open) async {
    if (_asking) return;
    _asking = true;
    try {
      await open();
    } finally {
      _asking = false;
    }
  }

  /// Asks for the rate and puts the member [me] on the team of [project].
  Future<bool> _addMe(Project project, String me) => openAddMe(
    context,
    widget.workspaceId,
    MemberProject(id: project.id, title: project.title, starts: project.starts),
    me: me,
  );

  /// Opens the form of a new project over [book], as the projects page does; the page then offers it.
  Future<bool> _create(ProjectBook book) => openProjectEditor(
    context,
    ProjectEditorRequest(
      workspaceId: widget.workspaceId,
      kind: ProjectKind.project,
      day: projectEditorDay(
        ProjectKind.project,
        projectToday(ref.read(businessCalendarProvider), ref.read(clockProvider).now()),
        null,
      ),
      scope: ProjectEditorScope(book: book),
    ),
  );

  @override
  Widget build(BuildContext context) => AsyncReadBody<ProjectBook>.part(
    value: ref.watch(projectListProvider(widget.workspaceId)),
    retryKey: const ValueKey('member-time-projects-retry'),
    onRetry: () => ref.invalidate(projectListProvider(widget.workspaceId)),
    data: (book) => _offers(context, book),
  );

  /// What can be done with the projects of [book].
  Widget _offers(BuildContext context, ProjectBook book) {
    final l10n = context.l10n, me = ref.watch(myMemberProvider).settled?.id;
    final open = [
      for (final p in book.projects)
        if (!p.closed) p,
    ];
    if (open.isEmpty) {
      return Column(
        key: const ValueKey('member-time-none-open'),
        children: [
          EmptyState(icon: Icons.work_outline, title: l10n.memberTimeNoneOpen, subtitle: l10n.memberTimeNoneOpenHow),
          FilledButton.icon(
            key: const ValueKey('member-time-new-project'),
            icon: const Icon(Icons.add),
            label: Text(l10n.projectsNew),
            onPressed: () => unawaited(_ask(() => _create(book))),
          ),
        ],
      );
    }
    return Column(
      key: const ValueKey('member-time-alone'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.memberTimeAddMeHow),
        const SizedBox(height: AppSpacing.sm),
        for (final project in open)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              // on a narrow page with large text the button goes under the title
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.sm,
                children: [
                  Text(project.title, style: Theme.of(context).textTheme.titleSmall),
                  FilledButton.tonal(
                    key: ValueKey('member-time-add-me-${project.id}'),
                    onPressed: me == null ? null : () => unawaited(_ask(() => _addMe(project, me))),
                    // a screen reader hears the buttons one by one: each names its project
                    child: Text(
                      l10n.memberTimeAddMe,
                      semanticsLabel: [l10n.memberTimeAddMe, project.title].join(', '),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
