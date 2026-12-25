// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3587 R1-a -- the main action under the thumb: a bar at the bottom of a
// page on a phone, never a floating button over the content. Its buttons
// share the width; the last one is the main action.
import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';
import 'kit_metrics.dart';

/// #4646 -- the height of the action bar on screen now (0 when none), so a floating notice rises above it instead of
/// covering the buttons it reports on (AppSnack reads it).
abstract final class BottomActionBarInset {
  static final ValueNotifier<double> height = ValueNotifier(0);
}

/// Keeps floating notices above [child], a bar at the end of the page, for as long as it is on screen.
class NoticesRiseAbove extends StatefulWidget {
  const NoticesRiseAbove({super.key, required this.child});

  final Widget child;

  @override
  State<NoticesRiseAbove> createState() => _NoticesRiseAboveState();
}

class _NoticesRiseAboveState extends State<NoticesRiseAbove> {
  double _reported = 0;

  /// Says the bar's height once it is laid out, and again when it changes.
  void _report() {
    if (!mounted) return;
    // a bar not laid out this frame (offstage, in a sheet still opening) has no size yet: nothing to report
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final height = box.size.height;
    if (height == _reported) return;
    _reported = height;
    BottomActionBarInset.height.value = height;
  }

  @override
  void dispose() {
    if (BottomActionBarInset.height.value == _reported) BottomActionBarInset.height.value = 0;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _report());
    return widget.child;
  }
}

class BottomActionBar extends StatelessWidget {
  const BottomActionBar({super.key, required this.actions, this.maxWidth});

  /// The buttons, the main one last.
  final List<Widget> actions;

  /// The width the buttons keep to, centred, on a page whose content stands
  /// in a column (a reading column on a wide window): the action stays under
  /// what it acts on. Null lets them share the whole width.
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final buttons = Row(
      spacing: KitMetrics.gap,
      children: [for (final a in actions) Expanded(child: a)],
    );
    return NoticesRiseAbove(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border(top: BorderSide(color: scheme.outlineVariant)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: KitMetrics.gap,
            ),
            child: switch (maxWidth) {
              final width? => Align(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: width),
                  child: buttons,
                ),
              ),
              null => buttons,
            },
          ),
        ),
      ),
    );
  }
}
