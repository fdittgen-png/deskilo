// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4935 -- how a Today card says that what it reads could not be read: the
// shared banner, with Try again repeating every read; never an empty day.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

import '../../core/ui/async_read_body.dart';

/// The first of [reads] that failed without a value, as the shared banner shows it; Try again invalidates [sources].
Widget? todayReadFailure(WidgetRef ref, List<AsyncValue<Object?>> reads, List<ProviderOrFamily> sources) {
  final failed = reads.where((r) => r.hasError && !r.hasValue).firstOrNull;
  if (failed == null) return null;
  return ReadFailureBanner(
    error: failed.error!,
    onRetry: () {
      for (final s in sources) {
        ref.invalidate(s);
      }
    },
  );
}
