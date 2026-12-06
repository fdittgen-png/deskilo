// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4644 -- two short fields of a form on one line where the room holds both (an IBAN and its BIC, a postal code and
// its city), one under the other where it does not. One tree for both, so a field keeps what was typed and its focus
// when the window is resized.
import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';

/// The measures of a [FieldPair].
abstract final class FieldPairMetrics {
  // content-fit: two fields on one line, each wide enough for its label and a value
  static const double pairMinWidth = 400;
}

/// [first] and [second] side by side from [FieldPairMetrics.pairMinWidth] of room, sharing it by [firstFlex] and
/// [secondFlex]; stacked below it.
class FieldPair extends StatelessWidget {
  const FieldPair({
    required this.first,
    required this.second,
    this.firstFlex = 1,
    this.secondFlex = 1,
    super.key,
  });

  final Widget first;
  final Widget second;
  final int firstFlex;
  final int secondFlex;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final paired = box.maxWidth >= FieldPairMetrics.pairMinWidth;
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
