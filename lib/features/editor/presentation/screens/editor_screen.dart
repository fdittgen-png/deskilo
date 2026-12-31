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
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../money/domain/room_level_kind.dart';
import '../../../money/providers/room_rental_providers.dart';
import '../../../plan/domain/level.dart';
import '../../../plan/providers/floor_plan_providers.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../delete_confirm_text.dart';
import '../widgets/whole_place_off_notice.dart';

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
      content: AppTextField(
        controller: controller,
        label: l10n.editorLevelNameLabel,
        autofocus: true,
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
/// opening a level opens its grid canvas (#34).
///
/// #4795 -- a Records page: the levels in their order as a table at the desk (cards on a phone), "Add level" in the
/// bar; a row opens its canvas, and its menu (the card's buttons on a phone) books it as a whole, renames it, moves
/// it up or down and deletes it.
class EditorScreen extends ConsumerWidget {
  const EditorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final levelsAsync = ref.watch(levelsProvider);
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final commands = _LevelCommands(context, ref);
    return MasterListPage(
      title: l10n.editorTitle,
      // #4795 -- the page's one main action is worded in its bar, never a floating button
      create: ListNew(
        key: const ValueKey('editor-add-level'),
        label: l10n.editorAddLevel,
        onPressed: workspace == null
            ? null
            : () => commands.add(workspace.id, levelsAsync.value?.length ?? 0),
      ),
      // #606 — the editor's contextual how-to; gated inside the widget.
      table: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const HelpHint(HelpHintId.editor),
          Expanded(child: _LevelsTable(read: levelsAsync, commands: commands)),
        ],
      ),
    );
  }
}

/// What the rows of the levels do, each write guarded: a refusal or a failure is said and the list read again.
class _LevelCommands {
  const _LevelCommands(this.context, this.ref);

  final BuildContext context;
  final WidgetRef ref;

  Future<void> _write(String message, Future<void> Function() action) async {
    await runGuarded(
      context,
      domain: 'plan',
      message: message,
      errorText: context.l10n.kitCommitFailed,
      action: action,
    );
    ref.invalidate(levelsProvider);
  }

  Future<void> add(String workspaceId, int count) async {
    final name = await _promptName(context, title: context.l10n.editorAddLevel);
    if (name == null || name.isEmpty || !context.mounted) return;
    await _write(
      'create level failed',
      () => ref.read(floorPlanRepositoryProvider).createLevel(workspaceId, name, count),
    );
  }

  Future<void> rename(Level level) async {
    final name = await _promptName(
      context,
      title: context.l10n.editorRenameLevel,
      initial: level.name,
    );
    if (name == null || name.isEmpty || !context.mounted) return;
    await _write(
      'rename level failed',
      () => ref.read(floorPlanRepositoryProvider).renameLevel(level.id, name),
    );
  }

  Future<void> delete(Level level) async {
    final l10n = context.l10n;
    final question = deleteLevelConfirmText(ref, l10n);
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.commonDelete),
        content: Text(question),
        actions: [
          TextButton(
            key: const ValueKey('editor-delete-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            key: const ValueKey('editor-delete-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await _write(
      'delete level failed',
      () => ref.read(floorPlanRepositoryProvider).deleteLevel(level.id),
    );
  }

  /// Moves the level at [from] of [levels] to [to].
  // #2010 — one atomic command carrying the order it was made from; a conflict or refusal saved nothing and says so,
  // and the list re-reads what the server holds.
  Future<void> move(List<Level> levels, int from, int to) async {
    final expected = levels.map((l) => l.id).toList();
    final ids = [...expected];
    ids.insert(to, ids.removeAt(from));
    bool? saved;
    await _write('reorder levels failed', () async {
      saved = (await ref.read(floorPlanRepositoryProvider).reorderLevels(
            levels.first.workspaceId,
            ids,
            expected: expected,
          ))
          .isSaved;
    });
    if (saved == false && context.mounted) {
      AppSnack.error(context, context.l10n.levelReorderStale);
    }
  }
}

/// The levels of [read] in their order: the order is the building's, so the table keeps it and never sorts.
class _LevelsTable extends StatelessWidget {
  const _LevelsTable({required this.read, required this.commands});

  final AsyncValue<List<Level>> read;
  final _LevelCommands commands;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final levels = read.recordRows;
    final place = {for (final (i, l) in levels.indexed) l.id: i};
    String booking(Level l) =>
        l.bookableAsWhole ? l10n.editorLevelBookableOn : l10n.editorLevelBookableOff;
    List<RecordAction<Level>> actions(Level l) {
      final i = place[l.id]!;
      return [
        // #466 — the whole-level booking is one tap away, its state said on the row.
        RecordAction(
          id: 'booking',
          label: l10n.levelBookableToggle,
          icon: l.bookableAsWhole ? Icons.layers : Icons.layers_outlined,
          onRun: (l) => _openLevelBooking(context, l),
        ),
        RecordAction(
          id: 'rename',
          label: l10n.editorRenameLevel,
          icon: Icons.edit_outlined,
          onRun: commands.rename,
        ),
        if (i > 0)
          RecordAction(
            id: 'up',
            label: l10n.spaceMoveUp,
            icon: Icons.arrow_upward,
            onRun: (_) => commands.move(levels, i, i - 1),
          ),
        if (i < levels.length - 1)
          RecordAction(
            id: 'down',
            label: l10n.spaceMoveDown,
            icon: Icons.arrow_downward,
            onRun: (_) => commands.move(levels, i, i + 1),
          ),
        RecordAction(
          id: 'delete',
          label: l10n.commonDelete,
          icon: Icons.delete_outline,
          destructive: true,
          onRun: commands.delete,
        ),
      ];
    }

    return RecordsTable<Level>(
      tableId: 'editor-levels',
      rows: levels,
      state: read.recordsState,
      error: read.error,
      onRetry: () => commands.ref.invalidate(levelsProvider),
      keyOf: (l) => l.id,
      nameOf: (l) => l.name,
      searchText: (l) => l.name,
      onOpen: (l) => context.push(Routes.editorLevel(l.id)),
      empty: Center(
        child: Padding(
          padding: AppSpacing.xlAll,
          child: Text(
            l10n.editorNoLevels,
            key: const ValueKey('editor-no-levels'),
            textAlign: TextAlign.center,
          ),
        ),
      ),
      columns: [
        RecordColumn(
          id: 'name',
          label: l10n.editorLevelNameLabel,
          flex: 3,
          hideable: false,
          cell: (_, l) => Text(l.name, key: ValueKey('editor-level-open-${l.id}'), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'booking',
          label: l10n.levelBookableToggle,
          flex: 2,
          cell: (_, l) => Text(booking(l)),
        ),
      ],
      rowActions: actions,
      cardBuilder: (context, l) => _LevelCard(
        key: ValueKey('editor-level-open-${l.id}'),
        level: l,
        subtitle: booking(l),
        actions: actions(l),
      ),
    );
  }
}

/// Opens [level]'s whole-level booking as a short task.
Future<void> _openLevelBooking(BuildContext context, Level level) =>
    showTask<void>(context, size: TaskSize.short, builder: (_) => _LevelBookingDialog(level: level));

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

  /// Whether the floor is rented from someone else, once changed here.
  bool? _rented;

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
    if (!mounted) return;
    if (_rented case final rented?) {
      final kind = rented ? LevelKind.external : LevelKind.own;
      if (!await runGuarded(
        context,
        domain: 'editor',
        message: 'level kind failed',
        errorText: l10n.roomRentLevelRefused,
        action: () => ref.read(roomRentalCommandProvider).setLevelKind(widget.level.workspaceId, widget.level.id, kind),
      )) {
        return;
      }
      ref.invalidate(roomRentalsProvider(widget.level.workspaceId));
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final savedRented = ref.watch(rentedFloorProvider((workspaceId: widget.level.workspaceId, levelId: widget.level.id)));
    return TaskChoice(
      title: widget.level.name,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppSwitchRow(
            key: const ValueKey('level-bookable-switch'),
            title: l10n.levelBookableToggle,
            subtitle: l10n.levelBookableDesc,
            value: _bookable,
            onChanged: (v) => setState(() => _bookable = v),
          ),
          WholePlaceOffNotice(bookable: _bookable),
          AppTextField(
            key: const ValueKey('level-price-field'),
            controller: _price,
            enabled: _bookable,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            label: l10n.levelPriceLabel,
          ),
          if (savedRented != null)
            AppSwitchRow(
              key: const ValueKey('level-rented-switch'),
              title: l10n.roomRentLevelExternal,
              value: _rented ?? savedRented,
              onChanged: (v) => setState(() => _rented = v),
            ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('editor-cancel-3'),
          onPressed: () => Navigator.of(context).maybePop(),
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

/// A level as a card on a phone: its name and booking on their own line, and its five actions on a line of their
/// own below, so a large text size never squeezes the name beside the buttons (320 dp at twice the text size).
class _LevelCard extends StatelessWidget {
  const _LevelCard({required this.level, required this.subtitle, required this.actions, super.key});

  final Level level;
  final String subtitle;
  final List<RecordAction<Level>> actions;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      ListTile(title: Text(level.name), subtitle: Text(subtitle)),
      Wrap(
        children: [
          for (final a in actions)
            IconButton(
              key: ValueKey('editor-level-${a.id}-${level.id}'),
              tooltip: a.unavailable ?? a.label,
              icon: Icon(a.icon),
              onPressed: a.unavailable == null ? () => a.onRun(level) : null,
            ),
        ],
      ),
    ],
  );
}
