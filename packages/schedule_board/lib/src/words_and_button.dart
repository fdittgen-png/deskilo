// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'look.dart';

/// The words of a line and its button at the end: beside each other, or the button below where it would leave the words too
/// little room. That is decided by the button alone, so lines with the same button all look the same.
class WordsAndButton extends StatelessWidget {
  const WordsAndButton({required this.words, this.button, this.first, this.least = _line, super.key});

  final Widget words;
  final Widget? button;

  /// How tall a line is at least, for words that may go on far below it: the button then stands beside that first part of
  /// them. In the middle of the words where it is null.
  final double? first;

  /// The room the words keep beside a button, at the usual size of text; a few words need less than those of a line.
  final double least;

  static const double _line = 232;

  @override
  Widget build(BuildContext context) => _Line(
    least: BoardLook.grown(context, least),
    first: first,
    direction: Directionality.of(context),
    children: [words, ?button],
  );
}

class _Line extends MultiChildRenderObjectWidget {
  const _Line({required this.least, required this.first, required this.direction, required super.children});

  final double least;
  final double? first;
  final TextDirection direction;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLine(least, first, direction);

  @override
  void updateRenderObject(BuildContext context, _RenderLine renderObject) =>
      renderObject.follow(least, first, direction);
}

class _Place extends ContainerBoxParentData<RenderBox> {}

class _RenderLine extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _Place>, RenderBoxContainerDefaultsMixin<RenderBox, _Place> {
  _RenderLine(this._least, this._first, this._direction);

  double _least;
  double? _first;
  TextDirection _direction;

  void follow(double least, double? first, TextDirection direction) {
    if (least == _least && first == _first && direction == _direction) return;
    _least = least;
    _first = first;
    _direction = direction;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _Place) child.parentData = _Place();
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth, words = firstChild!, button = childAfter(words);
    button?.layout(BoxConstraints(maxWidth: width), parentUsesSize: true);
    final taken = button?.size ?? Size.zero, below = button != null && width - taken.width < _least;
    words.layout(BoxConstraints.tightFor(width: below ? width : width - taken.width), parentUsesSize: true);
    final height = below ? words.size.height + taken.height : math.max(words.size.height, taken.height);
    final leftwards = _direction == TextDirection.rtl;
    // what the button stands in the middle of
    final beside = math.min(height, math.max(_first ?? height, taken.height));
    (words.parentData! as _Place).offset = Offset(
      leftwards && !below ? taken.width : 0,
      below ? 0 : (height - words.size.height) / 2,
    );
    if (button != null) {
      (button.parentData! as _Place).offset = Offset(
        leftwards ? 0 : width - taken.width,
        below ? words.size.height : (beside - taken.height) / 2,
      );
    }
    size = constraints.constrain(Size(width, height));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);
}

/// A line that [LineInk] lies on: all of it, with what stands beside the words.
class InkLine extends SingleChildRenderObjectWidget {
  const InkLine({required Widget super.child, super.key});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderInkLine();
}

class _RenderInkLine extends RenderProxyBox {}

/// The ink of the words of a line. They alone are tapped, for the button beside them does another thing; but what the tap
/// opens is the line, so all of the [InkLine] around it lights up.
class LineInk extends InkWell {
  const LineInk({
    required super.onTap,
    required super.child,
    super.canRequestFocus,
    super.excludeFromSemantics,
    super.borderRadius,
    super.key,
  });

  @override
  RectCallback getRectCallback(RenderBox referenceBox) => () {
    RenderObject? line = referenceBox;
    while (line != null && line is! _RenderInkLine) {
      line = line.parent;
    }
    if (line is! _RenderInkLine) return Offset.zero & referenceBox.size;
    return MatrixUtils.transformRect(line.getTransformTo(referenceBox), Offset.zero & line.size);
  };
}
