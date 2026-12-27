// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rules of choosing a place on the plan, without a widget: what may be chosen, what stands above it, what a tick does
// to the ticks inside it, and what a search finds.
import '../text/collation.dart';
import 'plan_places.dart';

/// How a place stands in a choice.
enum PlaceMark {
  free,
  chosen,

  /// Not chosen itself, but part of a place that is, where that takes it in.
  included,
}

/// One line of the choice: a place, how far it is moved in, and whether it can be chosen or only stands above one that can.
typedef PlaceLine = ({PlanPlace place, int depth, bool choosable, PlaceMark mark, bool folds, bool open});

/// The choice of one place or several out of [plan].
class PlaceChoice {
  PlaceChoice({required this.plan, required this.kinds, required this.chosen, this.insideChosen = true, this.offers});

  final PlanPlaces plan;

  /// The kinds of place that can be chosen.
  final Set<PlaceKind> kinds;

  /// What is chosen now, places that left the plan included.
  final List<PlaceRef> chosen;

  /// Whether a place inside a chosen one may be chosen too. Where not, a chosen place takes in all that is part of it.
  final bool insideChosen;

  /// Which places of those [kinds] are offered now; all of them without it.
  final bool Function(PlanPlace place)? offers;

  /// Whether [place] can be chosen, as far as its kind and the form go.
  bool mayChoose(PlanPlace place) => kinds.contains(place.kind) && (offers?.call(place) ?? true);

  /// The chosen places that are not on the plan any more.
  late final List<PlaceRef> gone = [
    for (final ref in chosen)
      if (plan[ref] == null) ref,
  ];

  /// What the choice shows: each place that can be chosen or is, and all that stands above one.
  late final Set<PlaceRef> _shown = {
    for (final p in plan.all)
      if (mayChoose(p) || chosen.contains(p.ref)) ...[p.ref, for (final up in plan.above(p)) up.ref],
  };

  /// Whether the plan has nothing to choose from.
  bool get isEmpty => _shown.isEmpty;

  /// The chosen place that takes [place] in, or null.
  PlanPlace? includedIn(PlanPlace place) =>
      insideChosen ? null : plan.above(place).where((up) => chosen.contains(up.ref)).firstOrNull;

  /// How [place] stands. One that is chosen inside a chosen one is said to be chosen, so that it can be taken off.
  PlaceMark markOf(PlanPlace place) {
    if (chosen.contains(place.ref)) return PlaceMark.chosen;
    return includedIn(place) == null ? PlaceMark.free : PlaceMark.included;
  }

  /// Whether something in [place], however deep, is chosen.
  bool holdsChosen(PlanPlace place) =>
      chosen.any((ref) => switch (plan[ref]) {
        final p? => plan.above(p).contains(place),
        null => false,
      });

  /// What is chosen after a tap on the tick of [ref]: taken off, or added. Where a chosen place takes in what is part of
  /// it, the ticks inside it go.
  List<PlaceRef> toggled(PlaceRef ref) {
    if (chosen.contains(ref)) {
      return [
        for (final c in chosen)
          if (c != ref) c,
      ];
    }
    final added = plan[ref];
    bool isInside(PlaceRef c) => switch (plan[c]) {
      final p? => plan.above(p).contains(added),
      null => false,
    };
    return [
      for (final c in chosen)
        if (insideChosen || !isInside(c)) c,
      ref,
    ];
  }

  /// The tree, line by line, of what is unfolded by [open]. A single site is no line of its own unless it can be chosen.
  List<PlaceLine> lines({required bool Function(PlanPlace place) open}) {
    final lines = <PlaceLine>[];
    void add(PlanPlace place, int depth) {
      if (!_shown.contains(place.ref)) return;
      final parts = [
        for (final p in plan.inside(place))
          if (_shown.contains(p.ref)) p,
      ];
      if (place.kind == PlaceKind.site && plan.sites.length == 1 && !_isChoice(place)) {
        for (final p in parts) {
          add(p, depth);
        }
        return;
      }
      final unfolded = parts.isNotEmpty && open(place);
      lines.add(_line(place, depth: depth, folds: parts.isNotEmpty, open: unfolded));
      if (!unfolded) return;
      for (final p in parts) {
        add(p, depth + 1);
      }
    }

    for (final top in plan.inside(null)) {
      add(top, 0);
    }
    return lines;
  }

  /// The places that can be chosen and whose full path holds every word of [search], in the plan's order.
  List<PlaceLine> found(String search) {
    final words = foldForSearch(search).split(RegExp(r'\s+'));
    return [
      for (final p in plan.all)
        if (_isChoice(p) && words.every(foldForSearch(plan.fullPath(p)).contains))
          _line(p, depth: 0, folds: false, open: false),
    ];
  }

  /// Whether [place] is a choice of its own, not only what stands above one.
  bool _isChoice(PlanPlace place) => mayChoose(place) || chosen.contains(place.ref);

  /// The line of [place].
  PlaceLine _line(PlanPlace place, {required int depth, required bool folds, required bool open}) =>
      (place: place, depth: depth, choosable: _isChoice(place), mark: markOf(place), folds: folds, open: open);
}
