// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'look.dart';

/// The words of a line and its button at the end: beside each other, or the button below where it would leave the words too
/// little room. That is decided by the button alone, so lines with the same button all look the same.
class WordsAndButton extends StatelessWidget {
  const WordsAndButton({required this.words, this.button, super.key});

  final Widget words;
  final Widget? button;

  /// The least a line keeps for its words beside a button, at the usual size of text.
  static const double _least = 232;

  @override
  Widget build(BuildContext context) =>
      _Line(least: BoardLook.grown(context, _least), direction: Directionality.of(context), children: [words, ?button]);
}

class _Line extends MultiChildRenderObjectWidget {
  const _Line({required this.least, required this.direction, required super.children});

  final double least;
  final TextDirection direction;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLine(least, direction);

  @override
  void updateRenderObject(BuildContext context, _RenderLine renderObject) => renderObject.follow(least, direction);
}

class _Place extends ContainerBoxParentData<RenderBox> {}

class _RenderLine extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _Place>, RenderBoxContainerDefaultsMixin<RenderBox, _Place> {
  _RenderLine(this._least, this._direction);

  double _least;
  TextDirection _direction;

  void follow(double least, TextDirection direction) {
    if (least == _least && direction == _direction) return;
    _least = least;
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
    (words.parentData! as _Place).offset = Offset(
      leftwards && !below ? taken.width : 0,
      below ? 0 : (height - words.size.height) / 2,
    );
    if (button != null) {
      (button.parentData! as _Place).offset = Offset(
        leftwards ? 0 : width - taken.width,
        below ? words.size.height : (height - taken.height) / 2,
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
