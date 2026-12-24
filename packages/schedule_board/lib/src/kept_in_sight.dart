// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Lays [child] where [alignment] has it, and where that is scrolled out of sight, at the start of what can still be seen:
/// the name of a booking that lasts all day stays while its hours go by. Only the painting follows, nothing is laid out
/// again.
class KeptInSight extends SingleChildRenderObjectWidget {
  const KeptInSight({required this.alignment, required super.child, super.key});

  final AlignmentGeometry alignment;

  @override
  RenderPositionedBox createRenderObject(BuildContext context) =>
      _RenderKept(alignment: alignment, textDirection: Directionality.of(context));

  @override
  void updateRenderObject(BuildContext context, RenderPositionedBox renderObject) => renderObject
    ..alignment = alignment
    ..textDirection = Directionality.of(context);
}

class _RenderKept extends RenderPositionedBox {
  _RenderKept({super.alignment, super.textDirection});

  /// Where [child] is drawn now.
  Offset _at(RenderBox child) {
    final lies = (child.parentData! as BoxParentData).offset;
    var seen = Offset.zero & size;
    RenderObject? view = RenderAbstractViewport.maybeOf(parent);
    while (view is RenderBox) {
      seen = seen.intersect(MatrixUtils.inverseTransformRect(getTransformTo(view), Offset.zero & view.size));
      view = RenderAbstractViewport.maybeOf(view.parent);
    }
    return Offset(
      textDirection == TextDirection.rtl
          ? math.min(lies.dx, math.max(seen.right - child.size.width, 0))
          : math.max(lies.dx, math.min(seen.left, size.width - child.size.width)),
      math.max(lies.dy, math.min(seen.top, size.height - child.size.height)),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child case final child?) context.paintChild(child, offset + _at(child));
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final Offset(:dx, :dy) = _at(child);
    transform.translateByDouble(dx, dy, 0, 1);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => switch (child) {
    null => false,
    final child => result.addWithPaintOffset(
      offset: _at(child),
      position: position,
      hitTest: (result, at) => child.hitTest(result, position: at),
    ),
  };
}
