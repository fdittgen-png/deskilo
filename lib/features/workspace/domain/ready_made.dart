// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which configurations are offered to a business of one kind. Pure Dart.
import 'known_business_kind.dart';
import 'workspace_template.dart';

/// The ready-made ones of [kind] among [all]: those with it as their main kind before those that also suit it. None while
/// [all] is not read, null, and without a kind. With [country] only those that are not made for another one.
List<WorkspaceTemplate> readyMadeFor(Iterable<WorkspaceTemplate>? all, KnownBusinessKind? kind, {String? country}) {
  if (all == null || kind == null) return const [];
  final main = <WorkspaceTemplate>[], also = <WorkspaceTemplate>[];
  for (final t in all) {
    if (t.visibility != TemplateVisibility.builtin) continue;
    if (country != null && (t.regional.countryCode ?? country) != country) continue;
    switch ([for (final code in t.kinds) KnownBusinessKind.fromCode(code)].indexOf(kind)) {
      case 0:
        main.add(t);
      case > 0:
        also.add(t);
    }
  }
  return [...main, ...also];
}

/// The configuration [chosenId] that still stands once the business is of [kind]: one made for other kinds is let go,
/// one that names no kind, or that [all] does not hold, stays.
String? choiceAfterKind(Iterable<WorkspaceTemplate>? all, String? chosenId, KnownBusinessKind? kind) {
  final chosen = all?.where((t) => t.id == chosenId).firstOrNull;
  return chosen == null || chosen.kinds.isEmpty || chosen.kinds.contains(kind?.code) ? chosenId : null;
}
