// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the identity form uses the room of the page or task it stands in: one column, short fields in pairs, or in a wide
// room what follows the fields beside them. Every arrangement is one tree whatever the width, so a window that is resized
// keeps what is typed, the caret and the focus.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/page_measures.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/kit/controls_beside.dart';
import '../../../../core/ui/kit/field_pair.dart';

/// [child] with the gap the fields of the identity form keep under them.
Widget underGap(Widget child) => Padding(padding: const EdgeInsets.only(bottom: AppSpacing.md), child: child);

/// How the identity form uses the room its host gives it.
enum PersonalInfoLayout {
  /// Every field on a line of its own, whatever the room.
  oneColumn,

  /// Short fields that belong together share a line where both labels are read whole.
  paired,

  /// As [paired], and in a wide room the preview and the host's extra section stand beside the fields, not after them.
  beside;

  /// The room from which [beside] stands in two columns.
  static const double besideMinRoom = WindowClass.expandedMinWidth;

  /// The widest a form [beside] what follows it is drawn: the column of a form and the column of a page's controls.
  static const double besideMaxWidth = kFormColumnWidth + AppSpacing.md + ControlsBesideMetrics.maxWidth;

  /// The width a page gives the form in [room]: both columns where they stand, the column of a form where they do not.
  static double widthIn(double room) => room >= besideMinRoom ? besideMaxWidth : kFormColumnWidth;

  /// Whether short fields may share a line.
  bool get pairs => this != oneColumn;

  /// [first] and [second], named [labels], on one line where the room holds both; one under the other elsewhere and in a
  /// form of one column. They share the line by [flex]; the [last] pair leaves the gap under it to what follows, and
  /// [minRoom] is the least room for a line.
  List<Widget> pair(
    (String, String) labels,
    Widget first,
    Widget second, {
    (int, int) flex = (1, 1),
    double minRoom = FieldPairMetrics.pairMinWidth,
    bool last = false,
  }) {
    if (!pairs) return [underGap(first), underGap(second)];
    final pair = FieldPair(
      labels: labels,
      minRoom: minRoom,
      firstFlex: flex.$1,
      secondFlex: flex.$2,
      first: first,
      second: second,
    );
    return [if (last) pair else underGap(pair)];
  }
}

/// The parts of the identity form in [layout]: [intro], the [fields], what comes [after] them, and [save].
class PersonalInfoArrangement extends StatelessWidget {
  const PersonalInfoArrangement({
    required this.layout,
    required this.intro,
    required this.fields,
    required this.after,
    required this.save,
    super.key,
  });

  final PersonalInfoLayout layout;

  /// Whose data this is and where it is printed.
  final String intro;
  final List<Widget> fields;

  /// The preview and the host's extra section.
  final List<Widget> after;

  /// The button that saves the whole form.
  final Widget save;

  /// [first] and [second] as the two columns of a wide room, and one after the other elsewhere.
  Widget _columns(BuildContext context, {required Widget first, required Widget second}) {
    final heading = context.l10n.personalInfoPreview;
    return FieldPair(
      labels: (heading, heading),
      minRoom: PersonalInfoLayout.besideMinRoom,
      firstFlex: kFormColumnWidth.toInt(),
      secondFlex: ControlsBesideMetrics.maxWidth.toInt(),
      first: first,
      second: second,
    );
  }

  /// [children] one under the other, each as wide as the column. Tab walks a column to its end before the one beside it:
  /// the reading order would weave between the two row by row.
  static Widget _column(List<Widget> children) => FocusTraversalGroup(
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: children),
  );

  @override
  Widget build(BuildContext context) {
    final beside = layout == PersonalInfoLayout.beside;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(intro, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: AppSpacing.lg),
        if (beside)
          _columns(context, first: _column(fields), second: _column(after))
        else ...[
          ...fields,
          if (layout.pairs) const SizedBox(height: AppSpacing.md),
          ...after,
        ],
        const SizedBox(height: AppSpacing.lg),
        // under the fields it saves, as wide as they are
        if (beside) _columns(context, first: save, second: const SizedBox.shrink()) else save,
      ],
    );
  }
}
