// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../l10n/context_l10n.dart';
import '../theme/app_radius.dart';

/// The zoom buttons of [CanvasControls]: in, out and recentre, each named for a screen reader.
class CanvasZoomCluster extends StatelessWidget {
  const CanvasZoomCluster({
    super.key,
    required this.onIn,
    required this.onOut,
    required this.onReset,
    required this.atMax,
    required this.atMin,
    this.horizontal = false,
  });

  /// The side of one square button: the Android floor for a touch target.
  static const double _side = 48;

  /// The room the buttons take: three squares and the two lines between them.
  static Size sizeOf({required bool horizontal}) => horizontal
      ? const Size(_side * 3 + 2, _side)
      : const Size(_side, _side * 3 + 2);

  final VoidCallback onIn;
  final VoidCallback onOut;
  final VoidCallback onReset;
  final bool atMax;
  final bool atMin;

  /// Lay the three buttons along the canvas's long axis (#1183).
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    // #1235 — three icon-only squares that a screen reader read out as
    // "button", "button", "button". The name is what makes them usable.
    Widget button(
      IconData icon,
      VoidCallback? onTap,
      String key,
      String label,
    ) => Material(
      color: scheme.surfaceContainerHighest,
      child: InkWell(
        key: ValueKey(key),
        onTap: onTap,
        child: Tooltip(
          message: label,
          child: SizedBox(
            // #1235 — 48, the Android floor. These were 40, and a
            // zoom control is exactly the kind of small square target
            // somebody with an unsteady hand misses.
            width: _side,
            height: _side,
            child: Icon(
              icon,
              size: 22,
              color: onTap == null
                  ? scheme.onSurfaceVariant.withValues(alpha: 0.4)
                  : scheme.onSurface,
            ),
          ),
        ),
      ),
    );
    return Container(
      decoration: BoxDecoration(
        borderRadius: AppRadius.lgAll,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Flex(
        direction: horizontal ? Axis.horizontal : Axis.vertical,
        mainAxisSize: MainAxisSize.min,
        children: [
          button(
            Icons.add,
            atMax ? null : onIn,
            'canvas-zoom-in',
            l10n.a11yZoomIn,
          ),
          if (horizontal)
            VerticalDivider(width: 1, color: scheme.outlineVariant)
          else
            Divider(height: 1, color: scheme.outlineVariant),
          button(
            Icons.remove,
            atMin ? null : onOut,
            'canvas-zoom-out',
            l10n.a11yZoomOut,
          ),
          if (horizontal)
            VerticalDivider(width: 1, color: scheme.outlineVariant)
          else
            Divider(height: 1, color: scheme.outlineVariant),
          button(
            Icons.center_focus_strong_outlined,
            onReset,
            'canvas-zoom-reset',
            l10n.a11yRecentre,
          ),
        ],
      ),
    );
  }
}
