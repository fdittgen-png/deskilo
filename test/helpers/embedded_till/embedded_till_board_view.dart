// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4452 (E01B) -- what a till board draws from a published layout, as the app's Dart reference computes it from its own
// layout model (TillLayout, #4448). The board's C (firmware/till/main/board_layout.c, #4589) computes the same view; both
// are held to contracts/embedded_till/v1/fixtures/layout_cases.json. The view's words are the fixture's.
import 'package:deskilo/features/money/domain/till_board_view.dart';
import 'package:deskilo/features/money/domain/till_layout.dart';

/// The view the board draws of [layout] when it sells the products [productIds], in the fixture's words: the app's own
/// reading (tillBoardViewOf) written as the board's C writes its own. Past the board's ceiling, no page and `over`.
Map<String, Object?> boardView(TillLayout layout, List<String> productIds) {
  final view = tillBoardViewOf(layout, productIds.toSet());
  if (view.over case final over?) return {'over': over.name, 'pages': const <Object?>[], 'sells': false};
  return {
    'pages': [
      for (final p in view.pages)
        {
          'name': p.name,
          'cols': p.cols,
          'rows': p.rows,
          'cells': [for (final c in p.cells) _cell(c)],
        },
    ],
    'sells': view.sells,
  };
}

Map<String, Object?> _cell(TillBoardCell b) {
  final c = b.cell;
  return {
    'kind': c.kind == TillWidgetKind.unknown ? 'other' : c.kind.wire,
    'col': c.col,
    'row': c.row,
    'col_span': c.colSpan,
    'row_span': c.rowSpan,
    if (c.kind == TillWidgetKind.itemKey) 'item': b.itemId,
    if (c.kind == TillWidgetKind.categoryKey) ...{'page': b.page, 'label': b.label},
    if (c.function case final f?) 'function': f == TillFunction.unknown ? 'other' : f.wire,
  };
}
