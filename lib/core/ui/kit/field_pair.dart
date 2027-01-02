// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4644 -- two short fields of a form on one line where the room holds both (an IBAN and its BIC, a postal code and
// its city), one under the other where it does not. One tree for both, so a field keeps what was typed and its focus
// when the window is resized.
import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';
import '../adaptive/window_class.dart';

/// The measures of a [FieldPair].
abstract final class FieldPairMetrics {
  // content-fit: two fields on one line, each wide enough for its label and a value
  static const double pairMinWidth = 400;
}

/// [first] and [second] side by side, sharing the room by [firstFlex] and [secondFlex]; stacked where they do not fit.
/// They fit from [FieldPairMetrics.pairMinWidth] of room, or, given their [labels], where each label is whole on one
/// line in its field at the reader's text size.
class FieldPair extends StatelessWidget {
  const FieldPair({
    required this.first,
    required this.second,
    this.firstFlex = 1,
    this.secondFlex = 1,
    this.labels,
    this.values,
    this.minRoom = 0,
    this.stackedOnPhone = false,
    super.key,
  });

  final Widget first;
  final Widget second;
  final int firstFlex;
  final int secondFlex;

  /// The two fields' labels: the pair stands side by side only where both are read whole.
  final (String, String)? labels;

  /// The values the two fields show, for choices out of a list: the pair stands side by side only where both are read
  /// whole beside the sign that opens the list.
  final (String, String)? values;

  /// The room a pair with [labels] asks for beside whole labels: a form that is one column on a phone gives
  /// [FieldPairMetrics.pairMinWidth].
  final double minRoom;

  /// Whether a window of a phone's width keeps one column, whatever the room.
  final bool stackedOnPhone;

  // content-fit: the room a field's own padding takes from its label, on both sides
  static const double _labelInset = 2 * AppSpacing.md;

  // content-fit: the room a choice takes from its value: its padding on both sides and the sign that opens the list
  static const double _choiceInset = 2 * AppSpacing.lg + 24;

  /// Whether [text], written in [style], is whole on one line in [width], at the reader's text size.
  bool _whole(BuildContext context, String text, double width, TextStyle? style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final whole = painter.width <= width;
    painter.dispose();
    return whole;
  }

  /// Whether the two stand side by side in [room].
  bool _paired(BuildContext context, double room) {
    if (stackedOnPhone && WindowClass.of(context) == WindowClass.compact) return false;
    final part = (room - AppSpacing.md) / (firstFlex + secondFlex);
    final type = Theme.of(context).textTheme;
    if (values case (final first, final second)?) {
      if (!_whole(context, first, part * firstFlex - _choiceInset, type.titleMedium) ||
          !_whole(context, second, part * secondFlex - _choiceInset, type.titleMedium)) {
        return false;
      }
    }
    final labels = this.labels;
    if (labels == null) return room >= FieldPairMetrics.pairMinWidth;
    if (room < minRoom) return false;
    return _whole(context, labels.$1, part * firstFlex - _labelInset, type.bodyLarge) &&
        _whole(context, labels.$2, part * secondFlex - _labelInset, type.bodyLarge);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final paired = _paired(context, box.maxWidth);
      return Flex(
        direction: paired ? Axis.horizontal : Axis.vertical,
        crossAxisAlignment: paired
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            flex: paired ? firstFlex : 0,
            fit: paired ? FlexFit.tight : FlexFit.loose,
            child: first,
          ),
          SizedBox(
            width: paired ? AppSpacing.md : 0,
            height: paired ? 0 : AppSpacing.md,
          ),
          Flexible(
            flex: paired ? secondFlex : 0,
            fit: paired ? FlexFit.tight : FlexFit.loose,
            child: second,
          ),
        ],
      );
    },
  );
}
