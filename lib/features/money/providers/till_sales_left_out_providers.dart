// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/trace/trace_logger.dart';
import '../data/supabase_till_sales_left_out.dart';
import '../domain/export_reach.dart';
import '../domain/till_in_returns.dart';
import '../domain/till_sales_left_out.dart';
import 'credit_providers.dart';

export '../domain/export_reach.dart';
export '../domain/till_in_returns.dart';
export '../domain/till_sales_left_out.dart';

/// Who counts the till's sales of a period; the Demo counts its own till's.
final tillSalesLeftOutReaderProvider = Provider<TillSalesLeftOutReader>(
  (ref) => SupabaseTillSalesLeftOut(ref.watch(moneyClientProvider)),
);

/// Who counts the sales the books do not hold. A reader that knows one count only gives it for everything.
@visibleForTesting
final tillSalesNotInBooksReaderProvider = Provider<TillSalesLeftOutReader>(
  (ref) => switch (ref.watch(tillSalesLeftOutReaderProvider)) {
    final TillSalesCounts counts => counts.ofBooks,
    final other => other,
  },
);

/// Who counts the sales a file written from the documents does not hold: every one of them.
final tillSalesNotInDocumentsReaderProvider = Provider<TillSalesLeftOutReader>(
  (ref) => switch (ref.watch(tillSalesLeftOutReaderProvider)) {
    final TillSalesCounts counts => counts.ofDocuments,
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

/// Who tells what the returns hold of the till; null where nobody does.
final tillInReturnsReaderProvider = Provider<TillInReturnsReader?>(
  (ref) => switch (ref.watch(tillSalesLeftOutReaderProvider)) {
    final TillSalesCounts counts => counts.inReturns,
    _ => null,
  },
);

/// What the returns of a period hold of the till; without an answer where the server does not have it in returns yet.
final tillInReturnsProvider = FutureProvider.autoDispose.family<({TillInReturns? till}), TillReturnPeriod>(
  (ref, period) async => (till: await ref.watch(tillInReturnsReaderProvider)?.read(period)),
  name: 'tillInReturnsProvider',
);

/// Who tells the till day by day; null where nobody does.
final tillVatDaysReaderProvider = Provider<TillVatDaysReader?>(
  (ref) => switch (ref.watch(tillSalesLeftOutReaderProvider)) {
    final TillSalesCounts counts => counts.byDay,
    _ => null,
  },
);

/// How far the till reaches. It never fails: a reading that did is told in its answer, because the files of the invoices are made
/// all the same.
final tillReachProvider = FutureProvider.autoDispose.family<TillReach, TillReachScope>(
  (ref, scope) => readTillReach(ref.watch(tillVatDaysReaderProvider), scope),
  name: 'tillReachProvider',
);

/// The last sale of [scope] as [reader] tells it, or why it is not known.
Future<TillReach> readTillReach(TillVatDaysReader? reader, TillReachScope scope) async {
  try {
    return TillReach(lastSale: await lastTillSale(reader, scope));
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'the last sale at the till could not be read', error: e, stackTrace: st);
    return TillReach(unread: e);
  }
}
