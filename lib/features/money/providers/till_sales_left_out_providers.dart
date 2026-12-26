// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_till_sales_left_out.dart';
import '../domain/till_sales_left_out.dart';
import 'credit_providers.dart';

export '../domain/till_sales_left_out.dart';

/// Who counts the till's sales of a period; the Demo counts its own till's.
final tillSalesLeftOutReaderProvider = Provider<TillSalesLeftOutReader>(
  (ref) => SupabaseTillSalesLeftOut(ref.watch(moneyClientProvider)),
);

/// What the books of a period leave out of the till: the one reading behind every page that says it.
final tillSalesLeftOutProvider = FutureProvider.autoDispose.family<List<TillSalesLeftOut>, TillSalesPeriod>(
  (ref, period) => ref.watch(tillSalesLeftOutReaderProvider).read(period),
  name: 'tillSalesLeftOutProvider',
);
