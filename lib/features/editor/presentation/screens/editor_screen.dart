// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/format/cents.dart';
import '../../../../core/help/help_hint.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../plan/domain/level.dart';
import '../../../plan/providers/floor_plan_providers.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../delete_confirm_text.dart';

Future<String?> _promptName(
  BuildContext context, {
  required String title,
  String initial = '',
}) {
  final l10n = context.l10n;
  final controller = TextEditingController(text: initial);
  return showAppDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(
          labelText: l10n.editorLevelNameLabel,
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('editor-rename-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('editor-rename-save'),
          onPressed: () => Navigator.of(context).pop(controller.text.trim()),
          child: Text(l10n.commonSave),
        ),
      ],
    ),
  );
}

/// Owner-only workspace editor (spec §10). This screen manages levels;
/// tapping a level opens its grid canvas (#34).
class EditorScreen extends ConsumerWidget {
  const EditorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final levelsAsync = ref.watch(levelsProvider);
    final workspace = ref.watch(currentWorkspaceProvider).value;

    return Scaffold(
      appBar: pageBar(context,
        title: l10n.editorTitle,
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('editor-add-level'),
        onPressed: workspace == null
            ? null
            : () async {
                final name = await _promptName(
                  context,
                  title: l10n.editorAddLevel,
                );
                if (name == null || name.isEmpty) return;
                final count = levelsAsync.value?.length ?? 0;
                await ref
                    .read(floorPlanRepositoryProvider)
                    .createLevel(workspace.id, name, count);
                ref.invalidate(levelsProvider);
              },
        icon: const Icon(Icons.add),
        label: Text(l10n.editorAddLevel),
      ),
      // #606 — the editor's contextual how-to; gated inside the widget.
      body: Column(children: [
        const HelpHint(HelpHintId.editor),
        Expanded(child: switch (levelsAsync) {
        AsyncData(value: final levels) when levels.isEmpty => Center(
            child: Padding(
              padding: AppSpacing.xlAll,
              child: Text(
                l10n.editorNoLevels,
                textAlign: TextAlign.center,
              ),
            ),
          ),
        AsyncData(value: final levels) => _LevelList(levels: levels),
        AsyncError(:final error) => ReadFailureBanner(
          error: error,
          onRetry: () => ref.invalidate(levelsProvider),
        ),
        _ => const LoadingView(),
        }),
      ]),
    );
  }
}

class _LevelList extends ConsumerWidget {
  const _LevelList({required this.levels});

  final List<Level> levels;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return ReorderableListView.builder(
      // #1181 — the add button overlays this list; it ends above it.
      padding: const EdgeInsets.only(bottom: kFabSafeBottom),
      itemCount: levels.length,
      buildDefaultDragHandles: false,
      // #667 — onReorder was deprecated after Flutter 3.41. onReorderItem
      // ALREADY applies the removed-item adjustment, so the historical
      // `newIndex > oldIndex ? newIndex - 1 : newIndex` correction must go
      // with it: keeping both would shift every downward drag by one.
      onReorderItem: (oldIndex, newIndex) async {
        final expected = levels.map((l) => l.id).toList();
        final ids = [...expected];
        final id = ids.removeAt(oldIndex);
        ids.insert(newIndex, id);
        // #2010 — one atomic command; a conflict or refusal saved nothing
        // and says so, and the list re-reads what the server holds.
        bool? saved;
        await runGuarded(
          context,
          domain: 'plan',
          message: 'reorder levels failed',
          action: () async {
            saved = (await ref.read(floorPlanRepositoryProvider).reorderLevels(
                  levels.first.workspaceId,
                  ids,
                  expected: expected,
                ))
                .isSaved;
          },
        );
        ref.invalidate(levelsProvider);
        if (!context.mounted || saved == null) return;
        if (saved == false) {
          AppSnack.error(
            context,
            l10n.levelReorderStale,
          );
        }
      },
      itemBuilder: (context, index) {
        final level = levels[index];
        return ListTile(
          key: ValueKey(level.id),
          leading: ReorderableDragStartListener(
            index: index,
            child: const Icon(Icons.drag_handle),
          ),
          title: Text(level.name),
          // #466: the whole-level booking state was invisible (buried
          // in the ⋮ menu) — say it on the row and open the tool with
          // one tap on the layers icon.
          subtitle: Text(
            level.bookableAsWhole
                ? (l10n.editorLevelBookableOn)
                : (l10n.editorLevelBookableOff),
          ),
          onTap: () => context.push(Routes.editorLevel(level.id)),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: ValueKey('editor-level-booking-${level.id}'),
                tooltip: l10n.levelBookableToggle,
                icon: Icon(
                  level.bookableAsWhole ? Icons.layers : Icons.layers_outlined,
                ),
                onPressed: () => showAppDialog<void>(
                  context: context,
                  builder: (_) => _LevelBookingDialog(level: level),
                ),
              ),
              MenuAnchor(
            builder: (context, controller, child) => IconButton(
              key: ValueKey('editor-level-actions-$index'),
              icon: const Icon(Icons.more_vert),
              tooltip: l10n.editorLevelActions,
              onPressed: () =>
                  controller.isOpen ? controller.close() : controller.open(),
            ),
            menuChildren: [
              MenuItemButton(
                key: ValueKey('editor-rename-level-$index'),
                onPressed: () async {
                  final name = await _promptName(
                    context,
                    title: l10n.editorRenameLevel,
                    initial: level.name,
                  );
                  if (name == null || name.isEmpty) return;
                  await ref
                      .read(floorPlanRepositoryProvider)
                      .renameLevel(level.id, name);
                  ref.invalidate(levelsProvider);
                },
                child: Text(l10n.editorRenameLevel),
              ),
              // Whole-level booking (0050): bookable toggle + half-day
              // price, per level.
              MenuItemButton(
                key: ValueKey('editor-level-bookable-toggle-$index'),
                onPressed: () => showAppDialog<void>(
                  context: context,
                  builder: (_) => _LevelBookingDialog(level: level),
                ),
                child: Text(
                  l10n.levelBookableToggle,
                ),
              ),
              MenuItemButton(
                key: ValueKey('editor-delete-2-$index'),
                onPressed: () async {
                  final confirmed = await showAppDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: Text(l10n.commonDelete),
                      content:
                          Text(deleteLevelConfirmText(ref, l10n)),
                      actions: [
                        TextButton(
                          key: ValueKey('editor-cancel-2-$index'),
                          onPressed: () => Navigator.of(context).pop(false),
                          child: Text(l10n.commonCancel),
                        ),
                        FilledButton(
                          key: ValueKey('editor-delete-$index'),
                          onPressed: () => Navigator.of(context).pop(true),
                          child: Text(l10n.commonDelete),
                        ),
                      ],
                    ),
                  );
                  if (confirmed != true) return;
                  await ref
                      .read(floorPlanRepositoryProvider)
                      .deleteLevel(level.id);
                  ref.invalidate(levelsProvider);
                },
                child: Text(l10n.commonDelete),
              ),
            ],
              ),
            ],
          ),
        );
      },
    );
  }
}


/// Owner dialog (0050): mark [level] bookable as one whole booking and
/// price it per half-day. Saves through setLevelBooking.
class _LevelBookingDialog extends ConsumerStatefulWidget {
  const _LevelBookingDialog({required this.level});

  final Level level;

  @override
  ConsumerState<_LevelBookingDialog> createState() =>
      _LevelBookingDialogState();
}

class _LevelBookingDialogState extends ConsumerState<_LevelBookingDialog> {
  late bool _bookable = widget.level.bookableAsWhole;
  late final TextEditingController _price = TextEditingController(
    text: widget.level.priceCents == 0
        ? ''
        : centsToMajor(widget.level.priceCents),
  );

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final cents = appFormatOf(context).parseMinor(_price.text) ?? 0;
    if (!await runGuarded(
      context,
      domain: 'editor',
      message: 'level booking save failed',
      errorText: l10n.workspaceGenericError,
      action: () => ref.read(floorPlanRepositoryProvider).setLevelBooking(
            widget.level.id,
            bookableAsWhole: _bookable,
            priceCents: cents,
          ),
    )) {
      return;
    }
    ref.invalidate(levelsProvider);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(scrollable: true,
      title: Text(widget.level.name),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SwitchListTile(
            key: const ValueKey('level-bookable-switch'),
            contentPadding: EdgeInsets.zero,
            title: Text(
              l10n.levelBookableToggle,
            ),
            subtitle: Text(
              l10n.levelBookableDesc,
            ),
            value: _bookable,
            onChanged: (v) => setState(() => _bookable = v),
          ),
          TextField(
            key: const ValueKey('level-price-field'),
            controller: _price,
            enabled: _bookable,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: l10n.levelPriceLabel,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('editor-cancel-3'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('level-booking-save'),
          onPressed: _save,
          child: Text(l10n.commonSave),
        ),
      ],
    );
  }
}
