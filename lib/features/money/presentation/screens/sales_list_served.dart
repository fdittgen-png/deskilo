// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A list read a page at a time, as its table takes it.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/kit/records_table.dart';
import '../../providers/sales_list_providers.dart';

/// What [list] says to its table beside the rows: counts and totals over all it found, and the next part while there is one.
RecordsServed servedList<R>(
  AsyncValue<SalesListShown<R>> list, {
  required ValueChanged<RecordsQuery> onQuery,
  required VoidCallback onMore,
}) {
  final shown = list.value;
  final page = shown?.page;
  return RecordsServed(
    onQuery: onQuery,
    matched: page?.matched ?? 0,
    counts: page?.counts ?? const {},
    totals: page?.totals ?? const {},
    narrowed: shown?.query.narrows ?? false,
    asking: list.isLoading,
    more: shown == null || page?.next == null
        ? null
        : RecordsMore(onMore: onMore, reading: shown.reading, failed: shown.failed),
  );
}
