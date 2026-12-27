// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderBase;

/// Has [source] read again when its last read failed. A reading built from other readings calls this for each of them
/// before it watches them: Try again repeats the reading alone, and a source that failed would hand out the same failure.
void readAgainIfFailed<T>(Ref ref, ProviderBase<AsyncValue<T>> source) {
  if (!ref.exists(source)) return;
  final last = ref.read(source);
  if (last.hasError && !last.isLoading) ref.invalidate(source);
}
