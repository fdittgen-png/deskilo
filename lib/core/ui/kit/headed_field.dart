// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A field of a form that stands in a row under column headings: the heading names it for the eye, so the field draws no
// label of its own, and still says it to a screen reader.
import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';

/// Around the fields of one row: the kit's fields inside draw no label and take the compact look.
class HeadedField extends InheritedWidget {
  const HeadedField({super.key, required super.child, this.headed = true});

  /// Whether a heading names the fields; false inside a headed row for a field that keeps its own label.
  final bool headed;

  /// The room above and below the text of a headed field, which has no label: one line of text is as high as a finger needs.
  static const EdgeInsets padding = EdgeInsets.symmetric(vertical: AppSpacing.md);

  /// Whether a heading names the field built in [context].
  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<HeadedField>()?.headed ?? false;

  /// The field [child], which says [label] to a screen reader where a heading stands for the drawn one.
  static Widget named(BuildContext context, {required String label, required Widget child}) => of(context) && label.isNotEmpty
      ? MergeSemantics(child: Semantics(label: label, child: child))
      : child;

  @override
  bool updateShouldNotify(HeadedField oldWidget) => headed != oldWidget.headed;
}
