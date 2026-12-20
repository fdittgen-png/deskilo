// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5117 -- the refusal of a second split of one combined rate, typed at the tax reference boundary.
import '../../../core/failure/app_failure.dart';

/// A split of a combined rate refused because another value of the country, [key], splits the same rate differently
/// on a common day (the server's DKL02 `rate_component_conflict`, 1226). Nothing was written.
final class RateComponentConflict implements TypedRefusal {
  const RateComponentConflict(this.key);

  final String key;

  @override
  String toString() => 'RateComponentConflict($key)';
}
