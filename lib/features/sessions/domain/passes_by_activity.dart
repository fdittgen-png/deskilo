// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The passes of a business under the activity they are limited to, for the pages that show, sell or buy them: which
// groups there are, in which order, and what stands over each. A page gives the passes it shows and draws the headings.
import '../../money/domain/service_category.dart';

/// What stands over a group of passes.
enum PassHeading {
  /// The name of the category, or of the categories, the passes are limited to.
  named,

  /// The passes are for more than one activity.
  severalActivities,

  /// The passes are for everything.
  allActivities,

  /// Nothing: the only group there is, or passes whose limits are not known.
  none,
}

/// Passes that stand together, in the order they were given.
class PassGroup<T> {
  const PassGroup(this.heading, this.passes, {this.categories = const []});

  final PassHeading heading;
  final List<T> passes;

  /// The categories a [PassHeading.named] group is called after, in the business's order; empty for any other.
  final List<ServiceCategory> categories;
}

/// [passes] in their groups: one group per activity in the order of [categories], then the passes for several
/// activities, then those for everything. A pass limited to no activity stands under the name of its own category, in
/// that category's place. [limitedTo] says which categories a pass is for, by id: empty for everything, null when it is
/// not known.
///
/// One group without a heading while there is nothing to tell apart: the [categories] are not read (null), none of them
/// is an activity (a retired one counts as long as one of the [passes] is limited to it), or a single group is left.
List<PassGroup<T>> passesByActivity<T>(
  List<T> passes,
  List<ServiceCategory>? categories,
  Set<String>? Function(T pass) limitedTo,
) {
  final together = [if (passes.isNotEmpty) PassGroup(PassHeading.none, passes)];
  if (categories == null || !_tellsApart(categories, passes.map(limitedTo))) return together;
  final groups = <String, PassGroup<T>>{};
  for (final pass in passes) {
    final (:heading, :under) = _standing(limitedTo(pass), categories);
    groups
        .putIfAbsent([heading.name, for (final c in under) c.id].join(' '), () => PassGroup(heading, [], categories: under))
        .passes
        .add(pass);
  }
  if (groups.length < 2) return together;
  int place(PassGroup<T> group) => switch (group.heading) {
    // first, where no heading above could be taken for theirs
    PassHeading.none => -1,
    PassHeading.named => categories.indexOf(group.categories.first),
    PassHeading.severalActivities => categories.length,
    PassHeading.allActivities => categories.length + 1,
  };
  return [
    for (var at = -1; at <= categories.length + 1; at++) ...groups.values.where((group) => place(group) == at),
  ];
}

/// Whether one of [categories] is an activity; a retired one counts only while one of the [limits] names it.
bool _tellsApart(List<ServiceCategory> categories, Iterable<Set<String>?> limits) => categories.any(
  (c) => c.isActivity && (!c.retired || limits.any((ids) => ids?.contains(c.id) ?? false)),
);

/// Where a pass limited to the categories [ids] stands, and the categories its heading names.
({PassHeading heading, List<ServiceCategory> under}) _standing(Set<String>? ids, List<ServiceCategory> categories) {
  if (ids != null && ids.isEmpty) return (heading: PassHeading.allActivities, under: const []);
  final own = [for (final c in categories) if (ids?.contains(c.id) ?? false) c];
  final activities = [for (final c in own) if (c.isActivity) c];
  return switch (activities.length) {
    0 => (heading: own.isEmpty ? PassHeading.none : PassHeading.named, under: own),
    1 => (heading: PassHeading.named, under: activities),
    _ => (heading: PassHeading.severalActivities, under: const []),
  };
}
