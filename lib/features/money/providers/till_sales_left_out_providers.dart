// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_till_sales_left_out.dart';
import '../domain/till_sales_left_out.dart';
import 'credit_providers.dart';

export '../domain/till_sales_left_out.dart';

/// Who counts the till's sales of a period; the Demo counts its own till's.
final tillSalesLeftOutReaderProvider = Provider<TillSalesLeftOutReader>(
  (ref) => SupabaseTillSalesLeftOut(ref.watch(moneyClientProvider)),
);

/// Who counts the sales the books do not hold. A reader that is not the server's, such as the Demo's, has no till in its
/// books and counts every sale for both.
@visibleForTesting
final tillSalesNotInBooksReaderProvider = Provider<TillSalesLeftOutReader>(
  (ref) => switch (ref.watch(tillSalesLeftOutReaderProvider)) {
    final SupabaseTillSalesLeftOut server => server.ofBooks,
    final other => other,
  },
);

/// Who counts the sales a file written from the documents does not hold: every one of them. A reader that is not the server's
/// counts for all alike.
final tillSalesNotInDocumentsReaderProvider = Provider<TillSalesLeftOutReader>(
  (ref) => switch (ref.watch(tillSalesLeftOutReaderProvider)) {
    final SupabaseTillSalesLeftOut server => server.ofDocuments,
    final other => other,
  },
);

/// What a file written from the documents of a period does not hold.
final tillSalesNotInDocumentsProvider = FutureProvider.autoDispose.family<List<TillSalesLeftOut>, TillSalesPeriod>(
  (ref, period) => ref.watch(tillSalesNotInDocumentsReaderProvider).read(period),
  name: 'tillSalesNotInDocumentsProvider',
);

/// What a file or a check that reads the books of a period does not hold.
final tillSalesNotInBooksProvider = FutureProvider.autoDispose.family<List<TillSalesLeftOut>, TillSalesPeriod>(
  (ref, period) => ref.watch(tillSalesNotInBooksReaderProvider).read(period),
  name: 'tillSalesNotInBooksProvider',
);

/// What the returns of a period leave out of the till: the one reading behind every page that says it.
final tillSalesLeftOutProvider = FutureProvider.autoDispose.family<List<TillSalesLeftOut>, TillSalesPeriod>(
  (ref, period) => ref.watch(tillSalesLeftOutReaderProvider).read(period),
  name: 'tillSalesLeftOutProvider',
);
