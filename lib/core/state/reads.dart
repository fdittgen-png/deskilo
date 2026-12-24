// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderBase;

/// How [reads] stand together: the first that failed, else the first on its way, else read.
AsyncValue<Object?> asOneRead(List<AsyncValue<Object?>> reads) =>
    reads.where((read) => read.hasError).firstOrNull ??
    reads.where((read) => read.isLoading).firstOrNull ??
    reads.first;

/// Reads again those of [reads] that failed or, where none did, all of them.
void repeatReads(WidgetRef ref, List<ProviderBase<AsyncValue<Object?>>> reads) {
  final failed = [
    for (final read in reads)
      if (ref.read(read).hasError) read,
  ];
  (failed.isEmpty ? reads : failed).forEach(ref.invalidate);
}
