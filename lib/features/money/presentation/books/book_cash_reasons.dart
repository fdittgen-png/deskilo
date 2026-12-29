// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/state/settled_value.dart';
import '../../domain/book_chart.dart';
import '../../domain/cash_reason.dart';
import '../../providers/credit_providers.dart';
import '../../providers/till_drawer_providers.dart';

/// The cash reasons whose names the books need for [mappings]: read only where a reason of the business's own has an
/// account, as the built-in ones have their words in the app. Until they are read, and where the reader may not see them,
/// there are none and the code stands for the name.
List<CashReason> bookCashReasons(WidgetRef ref, Iterable<BookMapping> mappings) {
  final own = mappings.any(
    (m) => m.role == BookRole.cashReason && BuiltinCashReason.of(m.qualifier ?? '') == BuiltinCashReason.unknown,
  );
  if (!own) return const [];
  return ref.watch(cashReasonsProvider(ref.watch(invoicingBusinessProvider).id)).settled ?? const []; // empty-ok: a reason nobody could read is called by its code
}
