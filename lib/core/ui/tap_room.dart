// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// A small control inside a line of text. It takes no more room than its words, so the line keeps its height, and it is
/// reached within a full target around them, by a finger and by a screen reader. What holds its line stands in a
/// [TapField]: a tap outside of the line would not arrive here otherwise.
class TapRoom extends SingleChildRenderObjectWidget {
  const TapRoom({super.key, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTapRoom();
}

/// What holds lines with a [TapRoom] in them: a tap within the room of a small control arrives at it, before it arrives at
/// what the field itself is there for.
class TapField extends SingleChildRenderObjectWidget {
  const TapField({super.key, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTapField();
}

class _RenderTapRoom extends RenderProxyBox {
  _RenderTapField? _field;

  Rect get _reach => Rect.fromCenter(
    center: size.center(Offset.zero),
    width: max(size.width, kMinInteractiveDimension),
    height: max(size.height, kMinInteractiveDimension),
  );

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    var above = parent;
    while (above != null && above is! _RenderTapField) {
      above = above.parent;
    }
    if (above is _RenderTapField) (_field = above)._rooms.add(this);
  }

  @override
  void detach() {
    _field?._rooms.remove(this);
    _field = null;
    super.detach();
  }

  @override
  Rect get semanticBounds => _reach;

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..isSemanticBoundary = true
      ..isMergingSemanticsOfDescendants = true;
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      super.hitTest(result, position: position) || _reached(result, position);

  /// Gives the control a tap at [position], beside its words but within its room.
  bool _reached(BoxHitTestResult result, Offset position) {
    final child = this.child;
    if (child == null || !_reach.contains(position)) return false;
    final center = child.size.center(Offset.zero);
    return result.addWithRawTransform(
      transform: MatrixUtils.forceToPoint(center),
      position: center,
      hitTest: (result, position) => child.hitTest(result, position: center),
    );
  }
}

class _RenderTapField extends RenderProxyBox {
  final _rooms = <_RenderTapRoom>{};

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    _RenderTapRoom? nearest;
    var distance = double.infinity;
    for (final room in _rooms) {
      final at = room.globalToLocal(position, ancestor: this);
      // a tap on the words of one is never the next one's
      if (room.size.contains(at)) return super.hitTestChildren(result, position: position);
      final away = (at - room.size.center(Offset.zero)).distance;
      if (room._reach.contains(at) && away < distance) (nearest, distance) = (room, away);
    }
    return nearest?._reached(result, nearest.globalToLocal(position, ancestor: this)) ??
        super.hitTestChildren(result, position: position);
  }
}
