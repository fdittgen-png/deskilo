// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 -- the till layout editor: the owner or an admin starts a till's layout from a trade template, places widgets on
// the grid of each size, moves and resizes them with buttons (never only by dragging), saves the draft and publishes it.
// Every step is checked before it is offered (till_layout_edits.dart); the server checks the same rules again on save.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/devices/connected_boards_provider.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/service_item.dart';
import '../../domain/till_board_bounds.dart';
import '../../domain/till_drawer.dart';
import '../../domain/till_layout.dart';
import '../../domain/till_layout_edits.dart';
import '../../domain/till_layout_port.dart';
import '../../domain/till_layout_templates.dart';
import '../../providers/money_providers.dart' show servicesProvider;
import '../../providers/till_drawer_providers.dart';
import '../../providers/till_layout_providers.dart';
import '../../providers/till_providers.dart' show tillPassesOfferedProvider;
import 'till_layout_canvas.dart';
import 'till_layout_editing.dart';
import 'till_layout_preview.dart';
import 'till_layout_words.dart';

class TillLayoutScreen extends ConsumerStatefulWidget {
  const TillLayoutScreen({super.key, required this.workspaceId, required this.tillId, required this.tillName});

  final String workspaceId;
  final String tillId;
  final String tillName;

  @override
  ConsumerState<TillLayoutScreen> createState() => _TillLayoutScreenState();
}

class _TillLayoutScreenState extends ConsumerState<TillLayoutScreen> {
  final _edit = TillLayoutEditing();

  TillLayoutPort get _port => ref.read(tillLayoutPortProvider);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _edit.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final draft = await _port.draft(widget.workspaceId, widget.tillId);
    final published = draft == null ? await _port.published(widget.workspaceId, widget.tillId) : null;
    if (mounted) _edit.loadedWith(draft: draft, published: published);
  }

  void _start(TillLayoutTemplate t) => _edit.start(t.build(widget.tillName, pageName: (p) => tillTemplatePageName(context.l10n, p)));

  /// The business's items for an item key; a failed read offers none, and the trace keeps why.
  Future<List<ServiceItem>> _items() => guardRead(
    domain: 'till',
    message: 'the items could not be read for a till key',
    read: () => ref.read(servicesProvider.future),
    fallback: (_) => const <ServiceItem>[],
  );

  Future<void> _add() async {
    final grid = _edit.grid;
    if (grid == null) return;
    final picked = await showTillWidgetPicker(context, _items,
        pages: [for (final p in _edit.layout!.pages) p.name], passes: ref.read(tillPassesOfferedProvider));
    if (picked == null || !mounted) return;
    final added = addCell(grid, picked.kind, params: picked.params);
    if (added == null) {
      AppSnack.info(context, context.l10n.tillLayoutNoRoom);
      return;
    }
    _edit.replaceGrid(added, select: added.cells.length - 1);
  }

  Future<void> _run(Future<int> Function(String requestId) command, String done, {required bool publish}) async {
    _edit.running(on: true);
    try {
      final version = await command(newRequestId());
      if (!mounted) return;
      _edit.done(savedVersion: publish ? null : version);
      AppSnack.success(context, done);
    } on TillLayoutRefused catch (e, st) {
      TraceLogger.instance.warn('till', 'a till layout was refused: ${e.kind.name}', error: e, stackTrace: st);
      if (!mounted) return;
      final l10n = context.l10n;
      AppSnack.error(context, switch (e.kind) {
        TillLayoutRefusalKind.stale => l10n.tillLayoutStale,
        TillLayoutRefusalKind.invalid => l10n.tillLayoutInvalid(e.reason),
        TillLayoutRefusalKind.other => l10n.tillDrawerFailed,
      });
    } finally {
      if (mounted) _edit.running(on: false);
    }
  }

  /// The layout as it stands, saved as another till's draft over that till's own version; published there by its editor.
  Future<void> _copy() async {
    final l10n = context.l10n;
    final tills = await guardRead(
      domain: 'till',
      message: 'the tills could not be read to copy a layout',
      read: () => ref.read(tillDrawerProvider(widget.workspaceId).future),
      fallback: (_) => const <DrawerTill>[],
    );
    if (!mounted) return;
    final to = await showTillChoice(context, l10n.tillLayoutCopyTo, [for (final t in tills) if (t.id != widget.tillId) (t, 'till-layout-copy-${t.id}', t.name)]);
    if (to == null || !mounted) return;
    final target = await _port.draft(widget.workspaceId, to.id);
    await _run(
      (id) => _port.save(widget.workspaceId, requestId: id, tillId: to.id, layout: TillLayout(name: to.name, pages: _edit.layout!.pages, orientation: _edit.layout!.orientation), expectedVersion: target?.version ?? 0),
      l10n.tillLayoutCopied(to.name),
      publish: true,   // this till's own draft keeps its version
    );
  }

  /// Back to the generated keys, once confirmed: the draft and the published layout are removed.
  Future<void> _reset() async {
    final l10n = context.l10n;
    final sure = await showAppDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(l10n.tillLayoutReset),
        content: Text(l10n.tillLayoutResetConfirm),
        actions: [
          TextButton(key: const ValueKey('till-layout-reset-cancel'), onPressed: () => Navigator.of(d).pop(false), child: Text(MaterialLocalizations.of(d).cancelButtonLabel)),
          FilledButton(key: const ValueKey('till-layout-reset-confirm'), onPressed: () => Navigator.of(d).pop(true), child: Text(l10n.tillLayoutReset)),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    await _run((id) async {
      await _port.reset(widget.workspaceId, requestId: id, tillId: widget.tillId);
      return 0;
    }, l10n.tillLayoutResetDone, publish: true);
    if (mounted) _edit.loadedWith();
  }

  Future<void> _save() => _run(
    (id) => _port.save(widget.workspaceId, requestId: id, tillId: widget.tillId, layout: _edit.layout!, expectedVersion: _edit.version),
    context.l10n.quoteDraftSaved,
    publish: false,
  );

  Future<void> _publish() async {
    final l10n = context.l10n;
    // #4543 -- a layout with nothing to sell is published only once the person knows the till keeps its generated keys
    if (!(_edit.layout?.sells ?? true)) {
      final sure = await showAppDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(l10n.tillLayoutPublish),
          content: Text(l10n.tillLayoutNothingToSell),
          actions: [
            TextButton(key: const ValueKey('till-layout-publish-cancel'), onPressed: () => Navigator.of(d).pop(false), child: Text(MaterialLocalizations.of(d).cancelButtonLabel)),
            FilledButton(key: const ValueKey('till-layout-publish-confirm'), onPressed: () => Navigator.of(d).pop(true), child: Text(l10n.tillLayoutPublish)),
          ],
        ),
      );
      if (sure != true || !mounted) return;
    }
    await _run(
      (id) => _port.publish(widget.workspaceId, requestId: id, tillId: widget.tillId, expectedVersion: _edit.version),
      l10n.tillLayoutPublished,
      publish: true,
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: _edit, builder: (context, _) => _page(context));

  Widget _page(BuildContext context) {
    final l10n = context.l10n;
    final layout = _edit.layout;
    final busy = _edit.busy;
    final dirty = _edit.dirty;
    // #4452 -- a till with a board: the layout is said to be past what a board draws before the board refuses it
    final boards = ref.watch(connectedTillBoardsProvider(widget.workspaceId)).value ?? const []; // empty-ok: boards not read (or not the reader's to see) are no board, and the board still refuses the layout itself
    final over = layout != null && boards.any((b) => b.tillId == widget.tillId) ? tillBoardOver(layout) : null;
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.tillLayoutTitle,
        actions: [
          if (layout != null)
            IconButton(
              key: const ValueKey('till-layout-reset'),
              tooltip: l10n.tillLayoutReset,
              icon: const Icon(Icons.restart_alt),
              onPressed: busy ? null : _reset,
            ),
          if (layout != null)
            IconButton(
              key: const ValueKey('till-layout-copy'),
              tooltip: l10n.tillLayoutCopy,
              icon: const Icon(Icons.copy_all_outlined),
              onPressed: busy ? null : _copy,
            ),
          // #4795 slice 8 -- a key is added from the page's bar, its one worded action; the canvas keeps its room
          if (layout != null)
            pageBarAction(
              key: const ValueKey('till-layout-add'),
              label: l10n.tillLayoutAdd,
              onPressed: busy ? null : _add,
            ),
          HelpDot(l10n.tillLayoutTitle, anchor: MoneyHelpAnchor.moneyTillLayout),
        ],
      ),
      // save and publish sit at the bottom, where a phone has the width for both
      bottomNavigationBar: layout == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        key: const ValueKey('till-layout-save'),
                        onPressed: busy || !dirty ? null : _save,
                        child: Text(l10n.commonSave),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      // #4795 slice 8 -- tonal: the page's one filled action is "Add a widget" in its bar
                      child: FilledButton.tonal(
                        key: const ValueKey('till-layout-publish'),
                        onPressed: busy || dirty || _edit.version == 0 ? null : _publish,
                        child: Text(l10n.tillLayoutPublish),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      body: !_edit.loaded
          ? const LoadingView()
          : layout == null
          ? _Templates(onPick: _start)
          : Column(
              children: [
                if (over != null)
                  Padding(
                    padding: const EdgeInsets.only(
                      left: AppSpacing.md,
                      top: AppSpacing.sm,
                      right: AppSpacing.md,
                    ),
                    child: Text(
                      l10n.tillLayoutBoardOver(TillBoardBounds.maxPages, TillBoardBounds.maxKeys),
                      key: const ValueKey('till-layout-board-over'),
                      style: TextStyle(color: Theme.of(context).colorScheme.error),
                    ),
                  ),
                Expanded(
                  child: _Editor(
                    layout: layout,
                    page: _edit.page,
                    size: _edit.size,
                    turnedUnsaved: _edit.turnedUnsaved,
                    selected: _edit.selected,
                    onPage: _edit.showPage,
                    onSize: _edit.showSize,
                    onTurn: _edit.turn,
                    onSelect: _edit.select,
                    onStep: _edit.step,
                    onRemove: _edit.remove,
                    onMove: _edit.moveTo,
                    onResize: _edit.resizeTo,
                    preview: _edit.preview,
                    onPreview: _edit.togglePreview,
                  ),
                ),
              ],
            ),
    );
  }
}

class _Templates extends StatelessWidget {
  const _Templates({required this.onPick});

  final void Function(TillLayoutTemplate) onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        Text(l10n.tillLayoutStartFrom, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        for (final t in TillLayoutTemplate.values)
          Card(
            child: ListTile(
              key: ValueKey('till-layout-template-${t.wire}'),
              title: Text(tillTemplateName(l10n, t)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => onPick(t),
            ),
          ),
      ],
    );
  }
}

class _Editor extends StatelessWidget {
  const _Editor({
    required this.layout,
    required this.page,
    required this.size,
    required this.turnedUnsaved,
    required this.selected,
    required this.onPage,
    required this.onSize,
    required this.onTurn,
    required this.onSelect,
    required this.onStep,
    required this.onRemove,
    required this.onMove,
    required this.onResize,
    required this.preview,
    required this.onPreview,
  });

  final TillLayout layout;
  final int page;
  final TillLayoutSize size;
  final bool turnedUnsaved;
  final int? selected;
  final ValueChanged<int> onPage;
  final ValueChanged<TillLayoutSize> onSize;
  final ValueChanged<TillOrientation> onTurn;
  final ValueChanged<int> onSelect;
  final ValueChanged<TillCellStep> onStep;
  final VoidCallback onRemove;
  final void Function(int index, int col, int row) onMove;
  final void Function(int index, int colSpan, int rowSpan) onResize;
  final bool preview;
  final VoidCallback onPreview;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final grid = tillEditGrid(layout.pages[page], size);
    final sel = selected;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, kFabSafeBottom),
      children: [
        Row(
          children: [
            Expanded(
              child: SegmentedButton<TillLayoutSize>(
                key: const ValueKey('till-layout-size'),
                segments: [for (final s in TillLayoutSize.classes) ButtonSegment(value: s, label: Text(tillSizeName(l10n, s)))],
                selected: {size.base},
                // #4600 -- another size opens held its usual way: the phone tall, the tablet and the desk wide
                onSelectionChanged: (s) => onSize(s.single),
              ),
            ),
            // #4600 -- wide or tall: the phone and the tablet are laid out both ways, the desk only wide
            IconButton(
              key: const ValueKey('till-layout-orientation'),
              tooltip: size.orientation == TillOrientation.wide ? l10n.tillLayoutOrientationTall : l10n.tillLayoutOrientationWide,
              isSelected: size.orientation == TillOrientation.tall,
              icon: const Icon(Icons.stay_current_landscape),
              selectedIcon: const Icon(Icons.stay_current_portrait),
              onPressed: size.base.held(TillOrientation.tall) == size.base.held(TillOrientation.wide)
                  ? null
                  : () => onTurn(size.orientation == TillOrientation.wide ? TillOrientation.tall : TillOrientation.wide),
            ),
            HelpDot(l10n.tillLayoutCanvasHelp, anchor: MoneyHelpAnchor.moneyTillLayoutCanvas),
          ],
        ),
        if (turnedUnsaved)
          Text(
            l10n.tillLayoutTurnedNote(tillSizeName(l10n, size.base)),
            key: const ValueKey('till-layout-turned-note'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        if (layout.pages.length > 1) ...[
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              for (var i = 0; i < layout.pages.length; i++)
                ChoiceChip(
                  key: ValueKey('till-layout-page-$i'),
                  label: Text(layout.pages[i].name),
                  selected: i == page,
                  onSelected: (_) => onPage(i),
                ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        if (grid != null) _canvasAndPreview(context, grid, sel),
        if (grid != null && sel != null && sel < grid.cells.length) ...[
          const SizedBox(height: AppSpacing.md),
          TillCellToolbar(grid: grid, index: sel, onStep: onStep, onRemove: onRemove),
        ],
      ],
    );
  }

  /// The canvas, and the preview beside it on a wide window or under a toggle on a narrow one (#4448 C).
  Widget _canvasAndPreview(BuildContext context, TillGrid grid, int? sel) {
    final canvas = TillLayoutCanvas(
      grid: grid,
      selected: sel,
      onSelect: onSelect,
      onMove: onMove,
      onResize: onResize,
      onStep: onStep,
    );
    if (MediaQuery.sizeOf(context).width >= WindowClass.expandedMinWidth) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 3, child: canvas),
          const SizedBox(width: AppSpacing.md),
          Expanded(flex: 2, child: TillLayoutPreview(grid: grid)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        canvas,
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const ValueKey('till-layout-preview-toggle'),
            icon: Icon(preview ? Icons.visibility_off_outlined : Icons.visibility_outlined),
            label: Text(context.l10n.tillLayoutPreviewShow),
            onPressed: onPreview,
          ),
        ),
        if (preview) TillLayoutPreview(grid: grid),
      ],
    );
  }
}
