// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A reading whose next part depends on the answer before it asks its provider
// again after a wait. If everybody left the page meanwhile, the provider is
// gone and the reading fails with an error that is no fault of the data.
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Runs [body], the whole of a reading, and keeps the provider of [ref] until
/// it has its answer or failed; then the provider is let go as usual. Only for
/// parts that depend on each other: whatever does not is asked before the first
/// wait, which needs no hold.
Future<T> readToEnd<T>(Ref ref, Future<T> Function() body) async {
  final hold = ref.keepAlive();
  try {
    return await body();
  } finally {
    hold.close();
  }
}
