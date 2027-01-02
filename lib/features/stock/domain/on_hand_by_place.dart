// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5759 -- each delivery is a lot of its own in the books, also when nobody gave it a code. Two deliveries of one item at
// one place were then two rows that read the same. A person sees one amount there: what has no lot code and is the same
// item, variant and place is added up; a lot with a code stays a row of its own. Pure.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'stock_page.dart';

/// What a person takes for one thing at one place, as long as no lot code tells two deliveries of it apart.
typedef _Same = ({String itemId, String locationId, String? variantId});

_Same _sameOf(StockOnHandRow r) => (itemId: r.itemId, locationId: r.locationId, variantId: r.variantId);

/// The [rows] read so far as they are shown. The reads give the rows of one item at one place one after the other, so a
/// sum is whole once another follows; while [more] rows follow, the last one waits for them: half a sum would read as what
/// is there.
List<StockOnHandRow> onHandByPlace(List<StockOnHandRow> rows, {required bool more}) {
  final open = more && rows.isNotEmpty ? _sameOf(rows.last) : null;
  final sums = <_Same, List<StockOnHandRow>>{};
  for (final r in rows) {
    if (r.lotCode == null) (sums[_sameOf(r)] ??= []).add(r);
  }
  final shown = <StockOnHandRow>[];
  for (final r in rows) {
    final same = _sameOf(r);
    if (r.lotCode != null) {
      shown.add(r);
    } else if (same != open && identical(sums[same]!.first, r)) {
      final parts = sums[same]!;
      shown.add(parts.length == 1 ? r : _together(parts));
    }
  }
  return shown;
}

/// One page of [read] after the cursor [after]. A page that holds one item at one place only is read on: nothing of it
/// could be shown yet ([onHandByPlace]).
Future<StockPage<StockOnHandRow>> readOnHand(Future<StockPage<StockOnHandRow>> Function(StockCursor? after) read, StockCursor? after) async {
  var page = await read(after);
  final rows = [...page.rows];
  while (!page.complete && page.next != null && rows.isNotEmpty && _sameOf(rows.first) == _sameOf(rows.last)) {
    page = await read(page.next);
    rows.addAll(page.rows);
  }
  return StockPage(rows: rows, complete: page.complete, next: page.next);
}

/// [rows] in the order the server gives them: those of one item together (the items of [order] first, then as they come),
/// and in them those of one place.
List<StockOnHandRow> onHandInOrder(List<StockOnHandRow> rows, List<String> order) {
  final rank = {for (final (i, item) in order.indexed) item: i};
  final item = <String, int>{}, place = <(String, String), int>{};
  for (final (i, r) in rows.indexed) {
    item.putIfAbsent(r.itemId, () => rank[r.itemId] ?? order.length + i);
    place.putIfAbsent((r.itemId, r.locationId), () => i);
  }
  final indexed = rows.indexed.toList()
    ..sort((a, b) {
      final byItem = item[a.$2.itemId]!.compareTo(item[b.$2.itemId]!);
      if (byItem != 0) return byItem;
      final byPlace = place[(a.$2.itemId, a.$2.locationId)]!.compareTo(place[(b.$2.itemId, b.$2.locationId)]!);
      return byPlace != 0 ? byPlace : a.$1.compareTo(b.$1);
    });
  return [for (final (_, r) in indexed) r];
}

StockOnHandRow _together(List<StockOnHandRow> parts) {
  final r = parts.first;
  return StockOnHandRow(
    workspaceId: r.workspaceId,
    itemId: r.itemId,
    itemName: r.itemName,
    lotId: null,
    lotCode: null,
    locationId: r.locationId,
    locationCode: r.locationCode,
    locationName: r.locationName,
    quantity: parts.fold(ExactQuantity.zero, (sum, p) => sum + p.quantity),
    unit: r.unit,
    variantId: r.variantId,
    variantLabel: r.variantLabel,
  );
}
