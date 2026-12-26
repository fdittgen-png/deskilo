// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line under the hour of an event, or of the time made of one, when who does it has other work of the projects then.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../domain/also_planned.dart';
import '../domain/project.dart';
import '../domain/project_time.dart';
import '../providers/project_providers.dart';
import 'project_editor_state.dart';
import 'project_words.dart';
import 'project_worker_choice.dart';

/// Says what the person or the supplier [editor] names has planned on the projects at the hour chosen. It holds nobody up:
/// while the work is read, and when it cannot be, there is nothing to say. Private bookings are never asked for.
class ProjectAlsoPlanned extends ConsumerWidget {
  const ProjectAlsoPlanned({super.key, required this.editor});

  final ProjectEditorState editor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final start = editor.start, planned = editor.kind == ProjectKind.event || editor.request.event != null;
    if (start == null || !planned) return const SizedBox.shrink();
    final people = ref.watch(projectPeopleProvider), offer = ProjectWorkerOffer(editor, people);
    final supplier = editor.kind == ProjectKind.event ? null : editor.supplier;
    // a form that does not ask who does it files the work of the person who uses the app
    final member = offer.shown ? offer.doer?.member : people.me.value?.id;
    if (member == null && supplier == null) return const SizedBox.shrink();
    // the days around it, so that typing a length asks for nothing new and work over midnight is found
    final day = DateTime.utc(editor.day.year, editor.day.month, editor.day.day);
    final read = ref.watch(
      projectDatedWorkProvider((
        workspaceId: editor.request.workspaceId,
        from: day.subtract(const Duration(days: 2)),
        to: day.add(const Duration(days: 3)),
      )),
    );
    final own = read.value?.entries.where(
      (e) => e.id != editor.request.event?.id && (supplier == null ? e.worker == member : e.supplier == supplier),
    );
    final minutes = readProjectMinutes(editor.fields.text(ProjectField.minutes)) ?? 0;
    final found = own == null ? null : alsoPlanned(own, start: start, minutes: minutes);
    if (found == null) return const SizedBox.shrink();
    return Text(
      _words(context, found),
      key: const ValueKey('project-also-planned'),
      style: Theme.of(context).textTheme.bodySmall,
    );
  }

  /// The first piece of work with its hours, and how many more there are.
  String _words(BuildContext context, AlsoPlanned found) {
    final l10n = context.l10n;
    final (:first, :more) = found;
    final work = first.label.isEmpty ? l10n.projectsKindEvent : first.label;
    final from = projectEntryClock(editor.calendar, first);
    final until = projectClock(editor.calendar, first.atTime!.add(Duration(minutes: first.minutes)));
    return more == 0
        ? l10n.projectsAlsoPlanned(work, from, until)
        : l10n.projectsAlsoPlannedMore(work, from, until, more);
  }
}
