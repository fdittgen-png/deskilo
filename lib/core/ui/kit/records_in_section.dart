// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4689 -- a records table inside a page that scrolls (a sectioned page's card): the table fills what it is given, so
// it is given the height of its rows, up to [maxRows] of them, and scrolls its rows past that. Cards on a phone are
// taller than rows at the desk. When the keyboard comes into the table, the page brings the whole table into view: the
// table scrolls its own rows, never the page around it.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../adaptive/window_class.dart';

/// Gives [table] the height of [rows] rows (at least one, at most [maxRows]) and its filter, header and footer.
class RecordsInSection extends StatelessWidget {
  const RecordsInSection({super.key, required this.rows, required this.table, this.maxRows = 8});

  final int rows;
  final Widget table;
  final int maxRows;

  /// The filter row, the header and the footer around the rows.
  static const double _chrome = 150;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final perRow = WindowClass.ofWidth(box.maxWidth) == WindowClass.compact ? 96.0 : 50.0;
      final height = _chrome + perRow * math.max(1, math.min(rows, maxRows));
      return Builder(
        builder: (shown) => Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onFocusChange: (inside) {
            if (inside) unawaited(Scrollable.ensureVisible(shown));
          },
          child: SizedBox(height: height, child: table),
        ),
      );
    },
  );
}
