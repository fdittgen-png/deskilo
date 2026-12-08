// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4455 terminal_layout_preview -- what a till board draws of a till's published layout, before a board is connected
// to it and on a connected board's card: each page at the board's proportions, the keys it runs, the ones it draws
// greyed out and why. It reads the layout as the board does (tillBoardViewOf); it is not a live board.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/devices/device_code.dart' show BoardProfile;
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/service_item.dart';
import '../../domain/till_board_bounds.dart';
import '../../domain/till_board_view.dart';
import '../../domain/till_layout.dart';
import '../../providers/money_providers.dart' show servicesProvider;
import '../../providers/till_layout_providers.dart';
import 'till_layout_words.dart';

/// The board's own width in pixels: the preview is drawn at it where the window has the room.
const double _boardWidth = 480;

/// #4600 -- the shape a page is drawn at: [profile]'s screen, or the E32R40T's 480 x 320 before a board is known.
double _aspectOf(BoardProfile? profile) => (profile ?? BoardProfile.e32r40t).screenWidth / (profile ?? BoardProfile.e32r40t).screenHeight;

/// Shows what a board draws of [tillName]'s published layout, at [profile]'s screen shape.
Future<void> showTillBoardPreview(
  BuildContext context, {
  required String workspaceId,
  required String tillId,
  required String tillName,
  BoardProfile? profile,
}) => showAppDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    key: const ValueKey('till-board-preview'),
    title: Text(context.l10n.devicePairingPreviewTitle(tillName)),
    content: SizedBox(
      width: _boardWidth,
      child: SingleChildScrollView(
        child: _Read(workspaceId: workspaceId, tillId: tillId, aspect: _aspectOf(profile)),
      ),
    ),
    actions: [
      TextButton(
        key: const ValueKey('till-board-preview-close'),
        onPressed: () => Navigator.of(context).pop(),
        child: Text(MaterialLocalizations.of(context).closeButtonLabel),
      ),
    ],
  ),
);

class _Read extends ConsumerWidget {
  const _Read({required this.workspaceId, required this.tillId, required this.aspect});

  final String workspaceId;
  final String tillId;
  final double aspect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (workspaceId: workspaceId, tillId: tillId);
    return AsyncReadBody<TillLayout?>.part(
      value: ref.watch(tillPublishedLayoutProvider(key)),
      onRetry: () => ref.invalidate(tillPublishedLayoutProvider(key)),
      data: (layout) => layout == null
          ? Text(
              context.l10n.devicePairingPreviewNone,
              key: const ValueKey('till-board-preview-none'),
            )
          : AsyncReadBody<List<ServiceItem>>.part(
              value: ref.watch(servicesProvider),
              onRetry: () => ref.invalidate(servicesProvider),
              data: (items) => _Preview(
                aspect: aspect,
                view: tillBoardViewOf(layout, {
                  for (final i in items)
                    // what the board's catalogue sells (counter_board_catalogue_v1): active and sellable
                    if (i.active && i.sellable) i.id,
                }),
                names: {for (final i in items) i.id: i.name},
              ),
            ),
    );
  }
}

/// The pages of [view] at a board's proportions, then what the board does not run.
class _Preview extends StatelessWidget {
  const _Preview({required this.view, required this.aspect, this.names = const {}});

  final TillBoardView view;
  final double aspect;

  /// The items' names, for an item key that names none.
  final Map<String, String> names;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final error = TextStyle(color: Theme.of(context).colorScheme.error);
    if (view.over != null) {
      return Text(
        l10n.devicePairingLayoutOver(
          TillBoardBounds.maxPages,
          TillBoardBounds.maxKeys,
        ),
        key: const ValueKey('till-board-preview-over'),
        style: error,
      );
    }
    final greyed = view.greyed.toList();
    final appOnly = {
      for (final c in greyed)
        if (c.state == TillBoardKey.appOnly) tillCellLabel(l10n, c.cell),
    };
    final gone = greyed.where((c) => c.state == TillBoardKey.itemGone).length;
    final noPage = greyed.where((c) => c.state == TillBoardKey.noPage).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!view.sells)
          Text(
            l10n.devicePairingPreviewNothing,
            key: const ValueKey('till-board-preview-nothing'),
            style: error,
          ),
        for (final (i, page) in view.pages.indexed) ...[
          Padding(
            padding: const EdgeInsets.only(
              top: AppSpacing.sm,
              bottom: AppSpacing.xs,
            ),
            child: Text(
              page.name,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          _Page(
            key: ValueKey('till-board-preview-page-$i'),
            page: page,
            l10n: l10n,
            names: names,
            aspect: aspect,
          ),
        ],
        if (appOnly.isNotEmpty)
          _Note(
            l10n.devicePairingPreviewAppOnly(appOnly.join(', ')),
            'till-board-preview-app-only',
          ),
        if (gone > 0)
          _Note(l10n.devicePairingPreviewGone(gone), 'till-board-preview-gone'),
        if (noPage > 0)
          _Note(
            l10n.devicePairingPreviewNoPage(noPage),
            'till-board-preview-no-page',
          ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text, this.id);

  final String text;
  final String id;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: Text(text, key: ValueKey(id)),
  );
}

/// One page at the board's 3:2, each key at its place; a key the board does not run is greyed out.
class _Page extends StatelessWidget {
  const _Page({
    super.key,
    required this.page,
    required this.l10n,
    required this.names,
    required this.aspect,
  });

  final TillBoardPage page;
  final AppLocalizations l10n;
  final Map<String, String> names;

  /// The board's screen, width over height.
  final double aspect;

  String _label(TillBoardCell c) {
    final cell = c.cell;
    if (cell.kind == TillWidgetKind.categoryKey) return c.label ?? '';
    final named = cell.kind == TillWidgetKind.itemKey && cell.label.isEmpty
        ? names[cell.itemId]
        : null;
    return named ?? tillCellLabel(l10n, cell);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme.bodySmall;
    return IgnorePointer(
      child: AspectRatio(
        aspectRatio: aspect,
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth / page.cols, h = box.maxHeight / page.rows;
            return DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: AppRadius.smAll,
              ),
              child: Stack(
                children: [
                  for (final c in page.cells)
                    Positioned(
                      left: c.cell.col * w,
                      top: c.cell.row * h,
                      width: c.cell.colSpan * w,
                      height: c.cell.rowSpan * h,
                      child: Padding(
                        padding: AppSpacing.xsAll,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: c.state == TillBoardKey.runs
                                ? scheme.secondaryContainer
                                : scheme.surface,
                            borderRadius: AppRadius.smAll,
                            border: Border.all(color: scheme.outlineVariant),
                          ),
                          child: Center(
                            child: Text(
                              _label(c),
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: text?.copyWith(
                                color: c.state == TillBoardKey.runs
                                    ? scheme.onSecondaryContainer
                                    : scheme.outline,
                                decoration: c.state == TillBoardKey.runs
                                    ? null
                                    : TextDecoration.lineThrough,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
