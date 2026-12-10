// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../theme/app_radius.dart';

/// A draggable scrollbar of [CanvasControls]: a thumb on a track along one side of the canvas.
class CanvasScrollbar extends StatelessWidget {
  const CanvasScrollbar({
    super.key,
    required this.horizontal,
    required this.trackLength,
    required this.thickness,
    required this.thumbStart,
    required this.thumbLength,
    required this.color,
    required this.onDrag,
  });

  final bool horizontal;
  final double trackLength;
  final double thickness;
  final double thumbStart;
  final double thumbLength;
  final Color color;
  final ValueChanged<double> onDrag;

  @override
  Widget build(BuildContext context) {
    final thumb = Positioned(
      left: horizontal ? thumbStart : 0,
      top: horizontal ? 0 : thumbStart,
      child: GestureDetector(
        onHorizontalDragUpdate: horizontal ? (d) => onDrag(d.delta.dx) : null,
        onVerticalDragUpdate: horizontal ? null : (d) => onDrag(d.delta.dy),
        child: Container(
          width: horizontal ? thumbLength : thickness,
          height: horizontal ? thickness : thumbLength,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.55),
            borderRadius: AppRadius.smAll,
          ),
        ),
      ),
    );
    return SizedBox(
      width: horizontal ? trackLength : thickness,
      height: horizontal ? thickness : trackLength,
      child: Stack(children: [thumb]),
    );
  }
}
