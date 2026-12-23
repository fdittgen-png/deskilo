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

  /// The read for a page that only shows people, told whether the app is being filmed.
  ///
  /// While [filming] it is [settledRead]: a name read before filming began never stays on the page. Otherwise a refresh
  /// that failed keeps the last answer beside the failure, so that who loses the connection can go on working with the
  /// people read before; only while it reads for another input is the answer of before gone. A page whose form saves a
  /// name it shows takes [settledRead] at all times.
  AsyncValue<T> shownRead({required bool filming}) => filming || isReloading ? settledRead : this;
}
