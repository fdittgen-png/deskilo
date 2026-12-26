// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/measured_size.dart';

/// The floor choice of Reserve and what it chooses: in a row above the list of
/// seats, and floating over the top right corner of the plan, which is told how
/// much of itself the choice covers.
class FloorChoiceFrame extends StatefulWidget {
  const FloorChoiceFrame({
    super.key,
    required this.floats,
    required this.choice,
    required this.content,
  });

  /// Whether the choice floats over the content rather than standing above it.
  final bool floats;

  final Widget choice;

  /// Builds the plan or the list; the size is what the floating choice covers
  /// in its top right corner, the distance to the edges included.
  final Widget Function(BuildContext context, Size covered) content;

  @override
  State<FloorChoiceFrame> createState() => _FloorChoiceFrameState();
}

class _FloorChoiceFrameState extends State<FloorChoiceFrame> {
  Size _covered = Size.zero;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: Column(
          children: [
            if (!widget.floats)
              Align(alignment: Alignment.topRight, child: widget.choice),
            Expanded(child: widget.content(context, _covered)),
          ],
        ),
      ),
      if (widget.floats)
        Positioned(
          top: 0,
          right: 0,
          child: MeasuredSize(
            onSize: (size) {
              if (mounted) setState(() => _covered = size);
            },
            child: Padding(padding: AppSpacing.smAll, child: widget.choice),
          ),
        ),
    ],
  );
}
