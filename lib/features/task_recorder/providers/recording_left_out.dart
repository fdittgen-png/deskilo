// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the person left out of each recording while reviewing it, so that the
// review, its exports and the guide made from it mean the same steps. In
// memory only: the recording itself is never changed.

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show Notifier, NotifierProvider;

/// The numbers of the steps left out, by the id of the recording.
class RecordingLeftOut extends Notifier<Map<String, Set<int>>> {
  // Not tied to the account: the id of a recording is random, and nobody
  // else ever opens it.
  @override
  Map<String, Set<int>> build() => const {};

  /// Leaves exactly [steps] out of the recording [id].
  void set(String id, Set<int> steps) =>
      state = {...state, id: Set.unmodifiable(steps)};
}

/// See [RecordingLeftOut].
final recordingLeftOutProvider =
    NotifierProvider<RecordingLeftOut, Map<String, Set<int>>>(
      RecordingLeftOut.new,
    );
