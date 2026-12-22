// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the editors of a quote and an order ask for a line's configured price.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_line_price_reader.dart';
import '../domain/line_price.dart';
import 'credit_providers.dart';

/// The reader of configured line prices, on the open business's own host.
final linePriceReaderProvider = Provider<LinePriceReader>(
  (ref) => SupabaseLinePriceReader(ref.watch(moneyClientProvider)),
);
