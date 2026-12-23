// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What a page may take from a read as the answer to what it asks NOW.
extension SettledValue<T> on AsyncValue<T> {
  /// The answer, or null while there is none for the present question.
  ///
  /// A provider that reads again keeps its last value, and [value] hands it
  /// out whatever the question was: after a change of business it is the list
  /// of the business before. This does not:
  /// - reading for another input (another business, another person): null;
  /// - reading the same thing again, asked for by an invalidation: the last
  ///   answer, so a refresh never empties a list;
  /// - a read that failed: null, because the error does not say which question
  ///   the value it still carries answers. The page shows the failure.
  T? get settled => isReloading || hasError ? null : value;

  /// The read itself with no other value in it than [settled], for a page that shows the progress and the failure too:
  /// while it reads for another input, and after a failed read, what the read held before is gone.
  AsyncValue<T> get settledRead => isReloading || hasError ? unwrapPrevious() : this;
}
