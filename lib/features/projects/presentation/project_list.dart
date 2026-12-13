// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project.dart';
import '../domain/project_dates.dart';
import 'project_words.dart';

/// Every project of [book], and under a calendar [day] that day's scheduled
/// entries; [onOpen] opens a project by its id.
class ProjectList extends ConsumerWidget {
  const ProjectList({
    super.key,
    required this.book,
    required this.customers,
    required this.onOpen,
    this.day,
  });

  final ProjectBook book;

  /// Customer name by subject id.
  final Map<String, String> customers;
  final ValueChanged<String> onOpen;
  final DateTime? day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final on = day;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final p in book.projects)
          Card(
            child: ListTile(
              key: ValueKey('project-${p.id}'),
              leading: const Icon(Icons.folder_outlined),
              title: Text(p.title),
              subtitle: Text(_line(l10n, p)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => onOpen(p.id),
            ),
          ),
        if (on != null)
          for (final e in book.timedOn(projectDay(on)))
            ListTile(
              key: ValueKey('project-event-${e.id}'),
              leading: Text(projectEntryClock(ref.watch(readyWorkspaceContextProvider)?.calendar, e)),
              title: Text(e.label),
              onTap: () => onOpen(e.project),
            ),
      ],
    );
  }

  String _line(AppLocalizations l10n, Project p) {
    final parts = projectLineParts(l10n, p, customers);
    return l10n.projectsListLine(
      projectCategoryText(l10n, p),
      parts.customer,
      p.starts,
      parts.ends,
    );
  }
}
