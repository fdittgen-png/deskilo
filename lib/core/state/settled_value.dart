// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../cache/read_failure.dart';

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

  /// The read for a page that only shows people; [keep] is `keepsShownPeopleProvider`, false while the app is filmed.
  ///
  /// With [keep], a refresh that failed for lack of a connection keeps the last answer beside the failure, so that a
  /// person without one goes on working with the people read before. A read the server refused, a read for another input
  /// and any failure without [keep] leave nothing from before: that is [settledRead]. A page whose form saves a name it
  /// shows takes [settledRead] at all times.
  AsyncValue<T> shownRead({required bool keep}) => keep && !isReloading && _offlineOrAnswered ? this : settledRead;

  /// Whether the read answered, or failed only because the server was not reached.
  bool get _offlineOrAnswered => switch (error) {
    null => true,
    final failure => classifyReadFailure(failure) == ReadFailure.transient,
  };
}
