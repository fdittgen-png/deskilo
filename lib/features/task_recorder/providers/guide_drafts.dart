// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The guides being edited. A change stays here from the moment it is made
// until it is kept or given up, so following a draft on the live app, or any
// other way off the page, loses nothing. In memory only, for one account.

import 'package:deskilo_task_recording/task_guide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show Notifier, NotifierProvider;

import 'recorder_providers.dart';

/// A guide with changes that were not kept yet.
class GuideDraft {
  const GuideDraft({
    required this.id,
    required this.guide,
    required this.kept,
    this.libraryId,
  });

  /// The id of its library guide, or one of its own for a new guide.
  final String id;
  final String? libraryId;

  /// As it stands in the editor.
  final TaskGuide guide;

  /// As it was before the changes.
  final TaskGuide kept;
}

/// The open drafts of the signed-in account, by their id.
class GuideDrafts extends Notifier<Map<String, GuideDraft>> {
  int _made = 0;

  @override
  Map<String, GuideDraft> build() {
    // The library is the account's: with another one the drafts are gone.
    ref.watch(guideStoreProvider);
    return const {};
  }

  /// An id for a guide that is not in the library.
  String newId() => 'new-${++_made}';

  /// Remembers [draft] as it is now.
  void hold(GuideDraft draft) => state = {...state, draft.id: draft};

  /// Forgets the draft [id]: it was kept, or its owner gave it up.
  void drop(String id) {
    if (state.containsKey(id)) state = {...state}..remove(id);
  }
}

/// See [GuideDrafts].
final guideDraftsProvider =
    NotifierProvider<GuideDrafts, Map<String, GuideDraft>>(GuideDrafts.new);
