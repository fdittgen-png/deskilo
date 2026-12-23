// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The title of a bar that names a record by more than words: the words and the
// record's number when both fit, the number alone when they do not. The number
// is never the part that is cut, and a screen reader always gets the whole name.
import 'package:flutter/widgets.dart';

/// The title of a page's bar or a record pane's header: its [text], and [whenCut], what the bar shows instead when
/// [text] does not fit its width (the part that tells this record from another, such as an invoice's number).
final class BarTitle {
  const BarTitle(this.text, {this.whenCut}) : loading = false;

  /// The title of a record whose name is still read: a grey line in the bar
  /// and in the crumbs, never empty words.
  const BarTitle.loading() : text = '', whenCut = null, loading = true;

  /// The whole name: the page's name for the crumbs and a screen reader.
  final String text;

  /// Drawn alone when [text] does not fit; null: [text] is never replaced.
  final String? whenCut;

  /// Whether the name is still read, so that [text] is empty for now.
  final bool loading;
}

/// [text] on one line when it fits the width given, else [whenCut] alone with [text] as its spoken label.
class CutTitle extends StatelessWidget {
  const CutTitle(this.text, {required this.whenCut, this.overflow, super.key});

  final String text;
  final String whenCut;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: DefaultTextStyle.of(context).style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final fits = painter.width <= box.maxWidth;
      painter.dispose();
      return fits
          ? Text(text, overflow: overflow)
          : Semantics(
              label: text,
              excludeSemantics: true,
              child: Text(whenCut, overflow: overflow),
            );
    },
  );
}
