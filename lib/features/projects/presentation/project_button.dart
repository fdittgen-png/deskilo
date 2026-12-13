// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project.dart';
import '../domain/project_dates.dart';
import '../providers/project_providers.dart';
import 'project_words.dart';
import 'projects_pages.dart';
import 'projects_screen.dart';

/// The way to the projects, for a person who issues invoices where
/// standalone invoicing is on. Under a calendar [day] it names that day's
/// scheduled entries instead of "Projects". In a page's bar on a phone (no
/// [day], the compact window class) it is the icon alone with its words as the
/// tooltip, so the bar's worded main action keeps its room.
class ProjectButton extends ConsumerWidget {
  const ProjectButton({super.key, this.day});

  final DateTime? day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = ref.watch(currentWorkspaceProvider).value;
    final allowed =
        ref
            .watch(myPermissionsProvider)
            .contains(WorkspacePermission.issueInvoices) &&
        ref
            .watch(enabledFeaturesSyncProvider)
            .contains(WorkspaceFeature.standaloneInvoicing);
    if (w == null || !allowed) return const SizedBox.shrink();
    final on = day;
    void open() => projectsPage.open<void>(context, ProjectsScreen(workspaceId: w.id, day: day));
    if (on == null && WindowClass.of(context) == WindowClass.compact) {
      return IconButton(
        key: const ValueKey('projects-button'),
        tooltip: context.l10n.projectsButton,
        icon: const Icon(Icons.work_outline),
        onPressed: open,
      );
    }
    final book = on == null ? null : ref.watch(projectBookProvider(w.id)).value;
    final events = book == null || on == null
        ? const <ProjectEntry>[]
        : book.timedOn(projectDay(on));
    return TextButton.icon(
      key: const ValueKey('projects-button'),
      icon: const Icon(Icons.work_outline),
      label: Text(
        events.isEmpty
            ? context.l10n.projectsButton
            : events
                  .map((e) => '${projectEntryClock(ref.watch(businessCalendarProvider), e)} ${e.label}')
                  .join(' · '),
        overflow: TextOverflow.ellipsis,
      ),
      onPressed: open,
    );
  }
}

/// The projects button under a calendar [day], for the screens that are handed
/// it.
Widget projectButtonFor(DateTime day) => ProjectButton(day: day);
