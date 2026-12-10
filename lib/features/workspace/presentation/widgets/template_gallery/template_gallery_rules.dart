// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the template gallery's rules, apart from its state. No widget, no provider.
import '../../../application/template_search.dart';
import '../../../domain/workspace_template.dart';

/// Whether the gallery shows [t]: it must carry every chosen tag; while a capability search runs, nothing shows
/// (no flicker of the word matches); once the search answered, its matches decide -- and an unavailable search
/// shows none; without one, the words decide ([byWords]).
bool galleryShows(
  WorkspaceTemplate t, {
  required Set<String> tags,
  required bool checking,
  required TemplateSearchResult? capability,
  required bool Function() byWords,
}) {
  if (!t.tags.toSet().containsAll(tags)) return false;
  if (checking) return false;
  if (capability != null) return !capability.unavailable && capability.matchedIds.contains(t.id);
  return byWords();
}
