// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reader of the check of a period (overridable in tests and in the demonstration, which works it out from its own
// rows). The check runs when a person asks for it, so no provider holds an answer: the page that asked does.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_period_check.dart';
import '../domain/period_check.dart';
import 'credit_providers.dart';

export '../domain/period_check.dart' show PeriodCheck, PeriodCheckReader;

final periodCheckReaderProvider = Provider<PeriodCheckReader>(
  (ref) => SupabasePeriodCheckReader(ref.watch(moneyClientProvider)),
);
