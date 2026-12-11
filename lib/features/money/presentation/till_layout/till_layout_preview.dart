// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 C -- the preview of the draft page at the size edited: the grid drawn with the till's own proportions (rows of
// 72) and labels, taking no tap. It draws the grid as the editor holds it; the till's own renderer needs a session, so
// this is what the cashier will see laid out, not a live till.
import 'package:flutter/material.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/till_layout.dart';
import 'till_layout_words.dart';

/// The height of one grid row at the till.
const double _tillRowHeight = 72;

class TillLayoutPreview extends StatelessWidget {
  const TillLayoutPreview({super.key, required this.grid});

  final TillGrid grid;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      key: const ValueKey('till-layout-preview'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.reportDesignerPreview,
                style: theme.textTheme.titleSmall,
              ),
            ),
            HelpDot(
              l10n.tillLayoutPreviewHelp,
              anchor: MoneyHelpAnchor.moneyTillLayoutPreview,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        IgnorePointer(
          child: LayoutBuilder(
            builder: (context, box) {
              final colWidth = box.maxWidth / grid.cols;
              return SizedBox(
                height: grid.rows * _tillRowHeight,
                child: Stack(
                  children: [
                    for (final c in grid.cells)
                      Positioned(
                        left: c.col * colWidth,
                        top: c.row * _tillRowHeight,
                        width: c.colSpan * colWidth,
                        height: c.rowSpan * _tillRowHeight,
                        child: Padding(
                          padding: AppSpacing.xsAll,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: scheme.secondaryContainer,
                              borderRadius: AppRadius.smAll,
                            ),
                            child: Center(
                              child: Text(
                                tillCellLabel(l10n, c),
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: scheme.onSecondaryContainer,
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
      ],
    );
  }
}
