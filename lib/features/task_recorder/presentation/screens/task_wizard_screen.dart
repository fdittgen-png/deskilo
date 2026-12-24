// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The task wizard: where a person records what they do, turns it into a
// guide, and follows guides step by step on the real app.
//
// One screen for the whole journey, so nothing is hidden behind an icon:
//   * Guides   — "My guides" (kept on this device) and the guides that
//                ship with the app, each with a Start button; a guide of
//                the person's own can be edited or deleted. "Add a guide"
//                offers the two ways in: from one of the recordings, or
//                from a task file or package.
//   * Recordings — Record a task, and the list of this account's
//                recordings, each with a one-tap "Make a guide".
//   * Tools    — open a task file in the local workbench (no account).
// Starting a guide needs the task recorder in this workspace and a
// signed-in account, as it always did; the screen says so when it cannot.

import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/files/file_drop.dart';
import '../../../../core/files/file_picker.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/row_menu.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/stored_guide.dart';
import '../../domain/stored_recording.dart';
import '../../guide/builtin_guides.dart';
import '../../guide/guide_destination.dart';
import '../../providers/guide_drafts.dart';
import '../../providers/recorder_providers.dart';
import '../recorder_labels.dart';
import '../recorder_pages.dart';
import '../route_classification.dart';
import '../start_guide.dart';
import 'guide_draft_screen.dart';
import 'recording_review_screen.dart';
import 'task_wizard/task_wizard_add_guide.dart';
import 'task_wizard_empty_line.dart';

class TaskWizardScreen extends ConsumerWidget {
  const TaskWizardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final available = ref.watch(taskRecorderAvailableProvider);
    return Scaffold(
      appBar: pageBar(context, title: l10n.taskWizardTitle),
      // #3818 — a task file dropped on the page goes where the menu's
      // "add from file" sends a picked one.
      body: FileDropZone(
        typeGroup: taskFileTypes(l10n),
        enabled: ref.watch(guideStoreProvider) != null,
        onFile: (file) async => openGuideFromTaskFile(context, file, ref),
        // #4795 -- a sectioned page: the guides that come with the app, my
        // guides, my recordings and the tools, each with its one action
        child: SectionedPage(
          key: const ValueKey('task-wizard'),
          id: 'task-wizard',
          header: [Text(l10n.taskWizardIntro)],
          sections: [
            PageSection(
              id: 'builtin',
              title: l10n.taskWizardBuiltIn,
              padded: true,
              children: [
                for (final g in BuiltinGuide.values)
                  ListTile(
                    key: ValueKey('task-wizard-builtin-${g.name}'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.assistant_navigation),
                    title: Text(builtinGuideTitle(l10n, g)),
                    trailing: FilledButton.tonal(
                      key: ValueKey('task-wizard-start-builtin-${g.name}'),
                      onPressed: () => startGuide(context, ref, builtinGuide(l10n, g)),
                      child: Text(l10n.guideStart),
                    ),
                  ),
                if (!available)
                  Text(
                    l10n.taskWizardUnavailable,
                    key: const ValueKey('task-wizard-unavailable'),
                    style: text.bodySmall,
                  ),
              ],
            ),
            PageSection(
              id: 'guides',
              title: l10n.taskWizardGuides,
              padded: true,
              action: Builder(
                builder: (button) => FilledButton.tonalIcon(
                  key: const ValueKey('task-wizard-add-guide'),
                  onPressed: () => addGuide(context, ref, fromFile: () => _addFromFile(context, ref), anchor: button),
                  icon: const Icon(Icons.library_add_outlined),
                  label: Text(l10n.taskWizardAddGuide),
                ),
              ),
              children: const [_MyGuides()],
            ),
            PageSection(
              id: 'recordings',
              title: l10n.taskWizardRecordings,
              padded: true,
              action: FilledButton.tonalIcon(
                key: const ValueKey('task-wizard-record'),
                onPressed: () => context.push(taskRecorderRoute),
                icon: const Icon(Icons.fiber_manual_record_outlined),
                label: Text(l10n.taskRecorderRecordATask),
              ),
              children: const [_Recordings()],
            ),
            PageSection(
              id: 'tools',
              title: l10n.taskWizardTools,
              padded: true,
              children: [
                ListTile(
                  key: const ValueKey('task-wizard-open-file'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.file_open_outlined),
                  title: Text(l10n.taskWorkbenchOpen),
                  subtitle: Text(l10n.taskWizardOpenFileHint),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(taskWorkbenchRoute),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The guides of the person: what is being edited, what is kept, and what
/// cannot be read. A failed read is said as such, never as "none".
class _MyGuides extends ConsumerWidget {
  const _MyGuides();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drafts = ref.watch(guideDraftsProvider).values;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final draft in drafts) _DraftTile(draft: draft),
        AsyncReadBody<GuideLibrary>.part(
          value: ref.watch(myGuidesProvider),
          onRetry: () => ref.invalidate(myGuidesProvider),
          retryKey: const ValueKey('task-wizard-guides-retry'),
          isEmpty: (library) =>
              library.guides.isEmpty && library.unreadable.isEmpty,
          data: (library) => _library(context, ref, library, drafts.isEmpty),
        ),
      ],
    );
  }

  /// The kept guides, or with [alone] and none kept the way to the first one.
  Widget _library(
    BuildContext context,
    WidgetRef ref,
    GuideLibrary library,
    bool alone,
  ) {
    final l10n = context.l10n;
    if (library.guides.isEmpty && library.unreadable.isEmpty) {
      if (!alone) return const SizedBox.shrink();
      return Builder(
        builder: (line) => TaskWizardEmptyLine(
          key: const ValueKey('task-wizard-no-guides'),
          text: l10n.taskWizardNoGuides,
          actionKey: const ValueKey('task-wizard-no-guides-add'),
          actionLabel: l10n.taskWizardAddGuide,
          onAction: () => unawaited(addGuide(context, ref, fromFile: () => _addFromFile(context, ref), anchor: line)),
        ),
      );
    }
    return Column(
      children: [
        for (final stored in library.guides) _GuideTile(stored: stored),
        for (final guide in library.unreadable)
          ListTile(
            key: ValueKey('task-wizard-unreadable-${guide.id}'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.error_outline),
            title: Text(l10n.taskWizardUnreadableGuide),
            subtitle: Text(l10n.taskWizardUnreadableGuideHint),
            trailing: IconButton(
              key: ValueKey('task-wizard-delete-unreadable-${guide.id}'),
              tooltip: l10n.taskWizardDeleteGuide,
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _GuideTile.delete(
                context,
                ref,
                guide.id,
                body: l10n.taskWizardUnreadableGuideBody,
              ),
            ),
          ),
      ],
    );
  }
}

/// A guide with changes that were not kept, to go on with.
class _DraftTile extends StatelessWidget {
  const _DraftTile({required this.draft});

  final GuideDraft draft;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListTile(
      key: ValueKey('task-wizard-draft-${draft.id}'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.edit_note),
      title: Text(l10n.guideDraftOpen(draft.guide.title ?? l10n.guideHostTitle)),
      subtitle: Text(l10n.guideDraftContinue),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => guideDraftPage.open<void>(context, GuideDraftScreen.open(draft)),
    );
  }
}

class _GuideTile extends ConsumerWidget {
  const _GuideTile({required this.stored});

  final StoredGuide stored;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final guide = stored.guide;
    return ListTile(
      key: ValueKey('task-wizard-guide-${stored.id}'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.route_outlined),
      title: Text(guide.title ?? (l10n.guideHostTitle)),
      subtitle: Text(
        l10n.taskRecorderStepCount(guide.steps.length),
      ),
      onTap: () => _edit(context, ref),
      trailing: Wrap(
        spacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilledButton.tonal(
            key: ValueKey('task-wizard-start-${stored.id}'),
            onPressed: () =>
                guide.steps.any(
                  (step) => guideStepRoute(guide.steps, step) == null,
                )
                ? _edit(context, ref)
                : startGuide(context, ref, guide),
            child: Text(l10n.guideStart),
          ),
          RowMenu(
            keyPrefix: 'task-wizard',
            buttonKey: ValueKey('task-wizard-menu-${stored.id}'),
            expand: false,
            actions: [
              RowAction(
                id: 'edit-${stored.id}',
                label: l10n.taskWizardEdit,
                // recorder-key-exempt: the RowMenu keys this entry <keyPrefix>-<id>
                onSelected: () => _edit(context, ref),
              ),
              RowAction(
                id: 'delete-${stored.id}',
                label: l10n.taskWizardDeleteGuide,
                destructive: true,
                // recorder-key-exempt: the RowMenu keys this entry <keyPrefix>-<id>
                onSelected: () => _delete(context, ref),
              ),
            ],
            child: const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    await guideDraftPage.open<void>(
      context,
      GuideDraftScreen(guide: stored.guide, libraryId: stored.id),
    );
    ref.invalidate(myGuidesProvider);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) => delete(
    context,
    ref,
    stored.id,
    body: context.l10n.taskWizardDeleteGuideBody,
  );

  /// Deletes the library guide [id] after one question, which says [body].
  static Future<void> delete(
    BuildContext context,
    WidgetRef ref,
    String id, {
    required String body,
  }) async {
    final l10n = context.l10n;
    final material = MaterialLocalizations.of(context);
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l10n.taskWizardDeleteGuide),
        content: Text(body),
        actions: [
          TextButton(
            key: const ValueKey('task-wizard-delete-cancel'),
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(material.cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('task-wizard-delete-confirm'),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(material.deleteButtonTooltip),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(guideStoreProvider)?.delete(id);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('recorder', 'guide not deleted (${e.runtimeType})', error: e, stackTrace: st);
      if (context.mounted) AppSnack.error(context, l10n.taskWizardGuideNotDeleted);
      return;
    }
    if (!context.mounted) return;
    // Changes of a deleted guide have nothing to be kept in.
    ref
      ..read(guideDraftsProvider.notifier).drop(id)
      ..invalidate(myGuidesProvider);
  }
}

class _Recordings extends ConsumerWidget {
  const _Recordings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AsyncReadBody<List<StoredRecording>>.part(
      value: ref.watch(myRecordingsProvider),
      onRetry: () => ref.invalidate(myRecordingsProvider),
      retryKey: const ValueKey('task-wizard-recordings-retry'),
      isEmpty: (recordings) => recordings.isEmpty,
      data: (recordings) => _list(context, ref, l10n, recordings),
    );
  }

  /// The recordings, or the way to the first one.
  Widget _list(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    List<StoredRecording> recordings,
  ) {
    if (recordings.isEmpty) {
      return TaskWizardEmptyLine(
        key: const ValueKey('task-wizard-no-recordings'),
        text: l10n.taskRecorderNoRecordings,
        actionKey: const ValueKey('task-wizard-no-recordings-record'),
        actionLabel: l10n.taskRecorderRecordATask,
        onAction: () => unawaited(context.push<void>(taskRecorderRoute)),
      );
    }
    return Column(
      children: [
        for (final stored in recordings)
          ListTile(
            key: ValueKey('task-wizard-recording-${stored.id}'),
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              stored.recording == null ? Icons.error_outline : Icons.list_alt,
            ),
            title: Text(
              stored.recording?.title ??
                  (l10n.taskRecorderUntitled),
            ),
            subtitle: Text(
              stored.recording == null
                  ? (l10n.taskRecorderUnreadable)
                  : '${l10n.taskRecorderStepCount(stored.recording!.steps.length)}'
                        ' · ${completenessLabel(l10n, stored.recording!.completeness)}',
            ),
            onTap: () async {
              await recordingReviewPage.open<void>(
                context,
                RecordingReviewScreen(stored: stored),
              );
              ref.invalidate(myRecordingsProvider);
            },
            trailing: stored.recording == null
                ? null
                : TextButton.icon(
                    key: ValueKey('task-wizard-make-guide-${stored.id}'),
                    onPressed: () => makeGuide(context, ref, stored),
                    icon: const Icon(Icons.route_outlined),
                    label: Text(l10n.taskWizardMakeGuide),
                  ),
          ),
      ],
    );
  }
}

Future<void> _addFromFile(BuildContext context, WidgetRef ref) async {
  if (ref.read(guideStoreProvider) == null) return;
  final XFile? file;
  try {
    file = await ref.read(filePickerProvider)(taskFileTypes(context.l10n));
  } on Object catch (e, st) {
    TraceLogger.instance.warn('recorder', 'picker failed', stackTrace: st);
    return;
  }
  if (file == null || !context.mounted) return;
  await openGuideFromTaskFile(context, file, ref);
}
