// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Shows the first of its children that has room at its full width, and the last where none has. A line of controls says
/// itself in several ways, from everything with its name to all of it folded into a menu, and no number of pixels has to
/// be right for every language, size of text and window.
class FirstThatFits extends StatefulWidget {
  const FirstThatFits({required this.children, super.key});

  final List<Widget> children;

  @override
  State<FirstThatFits> createState() => _FirstThatFitsState();
}

class _FirstThatFitsState extends State<FirstThatFits> {
  int _shown = 0;

  /// Known only once the children are measured; the keyboard follows a frame later.
  void _fits(int index) {
    if (index == _shown) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted && index != _shown) setState(() => _shown = index);
    });
  }

  @override
  Widget build(BuildContext context) => _Fit(
    onFit: _fits,
    children: [
      for (final (index, child) in widget.children.indexed) ExcludeFocus(excluding: index != _shown, child: child),
    ],
  );
}

class _Fit extends MultiChildRenderObjectWidget {
  const _Fit({required this.onFit, required super.children});

  final ValueChanged<int> onFit;

  @override
  MultiChildRenderObjectElement createElement() => _FitElement(this);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderFit(onFit);

  @override
  void updateRenderObject(BuildContext context, _RenderFit renderObject) => renderObject.onFit = onFit;
}

class _FitElement extends MultiChildRenderObjectElement {
  _FitElement(super.widget);

  @override
  void debugVisitOnstageChildren(ElementVisitor visitor) {
    final shown = (renderObject as _RenderFit)._shown;
    children.where((child) => child.renderObject == shown).forEach(visitor);
  }
}

class _FitData extends ContainerBoxParentData<RenderBox> {}

class _RenderFit extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _FitData>, RenderBoxContainerDefaultsMixin<RenderBox, _FitData> {
  _RenderFit(this.onFit);

  ValueChanged<int> onFit;
  RenderBox? _shown;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FitData) child.parentData = _FitData();
  }

  static double _fullWidth(RenderBox child) => child.getMaxIntrinsicWidth(double.infinity);

  RenderBox? _fitting(double width) =>
      getChildrenAsList().where((child) => _fullWidth(child) <= width).firstOrNull ?? lastChild;

  @override
  double computeMinIntrinsicWidth(double height) => lastChild?.getMinIntrinsicWidth(height) ?? 0;

  @override
  double computeMaxIntrinsicWidth(double height) => firstChild?.getMaxIntrinsicWidth(height) ?? 0;

  @override
  double computeMinIntrinsicHeight(double width) => _fitting(width)?.getMinIntrinsicHeight(width) ?? 0;

  @override
  double computeMaxIntrinsicHeight(double width) => _fitting(width)?.getMaxIntrinsicHeight(width) ?? 0;

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _fitting(constraints.maxWidth)?.getDryLayout(constraints) ?? constraints.smallest;

  @override
  void performLayout() {
    final children = getChildrenAsList(), shown = _shown = _fitting(constraints.maxWidth);
    for (final child in children) {
      if (child == shown) continue;
      // laid out in the room it would need, so that it is ready and never too wide
      child.layout(
        BoxConstraints(maxWidth: math.max(constraints.maxWidth, _fullWidth(child)), maxHeight: constraints.maxHeight),
      );
    }
    shown?.layout(constraints, parentUsesSize: true);
    size = shown?.size ?? constraints.smallest;
    if (shown != null) onFit(children.indexOf(shown));
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) => _shown?.getDistanceToActualBaseline(baseline);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      _shown?.hitTest(result, position: position) ?? false;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_shown case final shown?) context.paintChild(shown, offset);
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (_shown case final shown?) visitor(shown);
  }
}
