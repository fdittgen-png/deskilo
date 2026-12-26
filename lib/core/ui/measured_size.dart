// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Tells [onSize] how large [child] was laid out, after the frame in which its
/// size changed. For a control whose size depends on its words, where what lies
/// under it has to keep clear of it.
class MeasuredSize extends SingleChildRenderObjectWidget {
  const MeasuredSize({super.key, required this.onSize, required super.child});

  /// Called with each new size, once per change.
  final ValueChanged<Size> onSize;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasuredSize(onSize);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) => (renderObject as _RenderMeasuredSize).onSize = onSize;
}

class _RenderMeasuredSize extends RenderProxyBox {
  _RenderMeasuredSize(this.onSize);

  ValueChanged<Size> onSize;
  Size? _told;

  @override
  void performLayout() {
    super.performLayout();
    final now = size;
    if (now == _told) return;
    _told = now;
    // After the frame: the listener rebuilds, which layout does not allow.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached && _told == now) onSize(now);
    });
  }
}
