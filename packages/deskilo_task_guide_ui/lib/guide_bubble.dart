// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The task wizard, minimised: the pane folds into one small circle the
// person can drag out of the way. A tap opens its menu of the pane's
// actions (guide_bubble_menu.dart), the guide itself among them.
// The pointer on the control stays; only the explanation is put aside.

import 'package:flutter/material.dart';

import 'guide_words.dart';
import 'src/guide_sizes.dart';

/// Diameter of the circle: above the 48 dp touch target.
const double guideBubbleSize = 56;

/// The guide folded away: a circle with the number of the step.
class GuideBubble extends StatelessWidget {
  /// A circle at [position] on a layer of the size [bounds].
  const GuideBubble({
    required this.words,
    required this.position,
    required this.bounds,
    required this.current,
    required this.total,
    required this.onMove,
    required this.onTap,
    super.key,
  });

  /// What the circle is called.
  final GuideWords words;

  /// Top-left corner, in the layer's coordinates.
  final Offset position;

  /// The layer's own size.
  final Size bounds;

  /// The number of the step the reader is at, of [total].
  final int current;
  final int total;

  /// Told where the reader drags the circle to.
  final ValueChanged<Offset> onMove;

  /// Opens the circle's menu.
  final VoidCallback onTap;

  /// Keeps the circle fully on the layer.
  Offset clamp(Offset p) => clampTo(p, bounds);

  /// Keeps a circle at [p] fully within [bounds].
  static Offset clampTo(Offset p, Size bounds) => Offset(
    p.dx.clamp(0.0, (bounds.width - guideBubbleSize).clamp(0.0, double.infinity)),
    p.dy.clamp(0.0, (bounds.height - guideBubbleSize).clamp(0.0, double.infinity)),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = words.restore(current, total);
    final at = clamp(position);
    return Positioned(
      left: at.dx,
      top: at.dy,
      width: guideBubbleSize,
      height: guideBubbleSize,
      child: Semantics(
        key: const ValueKey('guide-host-bubble-semantics'),
        button: true,
        label: label,
        onTap: onTap,
        child: ExcludeSemantics(
          child: GestureDetector(
            key: const ValueKey('guide-host-bubble'),
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            onPanUpdate: (d) => onMove(clamp(at + d.delta)),
            child: Material(
              elevation: 6,
              shape: const CircleBorder(),
              color: scheme.primaryContainer,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(Icons.assistant_navigation, color: scheme.onPrimaryContainer),
                  Positioned(
                    right: 2,
                    top: 2,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        borderRadius: GuideSizes.noticeCorners,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: GuideSizes.counterInset,
                          vertical: GuideSizes.hairline,
                        ),
                        child: Text(
                          '$current/$total',
                          key: const ValueKey('guide-host-bubble-progress'),
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: scheme.onPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
