// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/asked_refund.dart';
import 'event_providers.dart';

export 'event_providers.dart' show invalidateBookingData;

/// The refunds that wait for a decision, as far as the events are read.
final askedRefundsProvider = Provider.autoDispose<AsyncValue<List<AskedRefund>>>(
  (ref) => ref.watch(eventsProvider).whenData(askedRefundsOf),
);

/// The invoices of which a further payment waits, as far as the events are read.
final furtherPaymentsProvider = Provider.autoDispose<AsyncValue<Set<String>>>(
  (ref) => ref.watch(eventsProvider).whenData(furtherPaymentsOf),
);

/// Reads the refunds that wait for a decision again.
void readAskedRefundsAgain(WidgetRef ref) => ref.invalidate(eventsProvider);
