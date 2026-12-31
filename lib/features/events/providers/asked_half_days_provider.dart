// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/asked_half_days.dart';
import 'event_providers.dart';

export 'event_providers.dart' show eventRepositoryProvider, eventsProvider;

/// The half days the person looking asked for in a month ('YYYY-MM') that wait for a decision, as far as the events are
/// read.
final askedHalfDaysProvider = Provider.autoDispose
    .family<AsyncValue<int>, String>((ref, period) {
      final memberId = ref.watch(
        requestReaderProvider.select((reader) => reader.memberId),
      );
      return ref
          .watch(eventsProvider)
          .whenData(
            (events) =>
                askedHalfDaysOf(events, memberId: memberId, period: period),
          );
    });
