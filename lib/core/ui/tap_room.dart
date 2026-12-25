// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/semantics.dart';

/// A small control inside a line of text. It takes no more room than its words, so the line keeps its height, and it is
/// reached within a full target around them, by a finger and by a screen reader. What holds the line must reach as far:
/// a tap outside of the parent never arrives here.
class TapRoom extends SingleChildRenderObjectWidget {
  const TapRoom({super.key, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTapRoom();
}

class _RenderTapRoom extends RenderProxyBox {
  Rect get _reach => Rect.fromCenter(
    center: size.center(Offset.zero),
    width: max(size.width, kMinInteractiveDimension),
    height: max(size.height, kMinInteractiveDimension),
  );

  @override
  Rect get semanticBounds => _reach;

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config.isSemanticBoundary = true;
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (super.hitTest(result, position: position)) return true;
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
