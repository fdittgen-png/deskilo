// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The plan as a tree to choose places from: a search, then the sites, floors, rooms, tables and seats, each folding what is
// part of it. It holds no choice of its own: it shows the one it is given and says which place was tapped.
import 'package:flutter/material.dart';

import '../../l10n/context_l10n.dart';
import '../../places/place_choice.dart';
import '../../places/plan_places.dart';
import '../../theme/app_spacing.dart';
import '../adaptive/task_session.dart';
import '../kit/search_field.dart';
import 'place_line_tile.dart';
import 'place_words.dart';

/// How a form dresses the lines of the tree: the start of their keys, and what it adds to a place.
class PlaceLineLook {
  const PlaceLineLook({required this.keyPrefix, this.keyOf, this.note, this.nameOf});

  /// What the keys of the search, the lines and the notices start with.
  final String keyPrefix;

  /// The key of a place's line, where a form has its own; else [keyPrefix], the kind and the id.
  final String Function(PlanPlace place)? keyOf;

  /// What stands behind a place that can be chosen, in words ("Without a price"); null says nothing.
  final String? Function(PlanPlace place)? note;

  /// The name the record keeps of a place, for one that left the plan.
  final String? Function(PlaceRef ref)? nameOf;

  /// The key of the line of [place].
  String lineKey(PlanPlace place) => keyOf?.call(place) ?? refKey(place.ref);

  /// The key of the line of a place known only by [ref].
  String refKey(PlaceRef ref) => '$keyPrefix-${ref.kind}-${ref.id}';
}

/// The tree of [choice]. A tap on a place that can be chosen, or on one that left the plan, gives it to [onTapped]; the
/// form decides what that changes. With [none], the first line is the choice of no place at all.
class PlaceTree extends StatefulWidget {
  const PlaceTree({
    required this.choice,
    required this.several,
    required this.look,
    required this.onTapped,
    this.none,
    super.key,
  });

  final PlaceChoice choice;

  /// Whether several places are chosen, with ticks; else one, whose line is marked.
  final bool several;
  final PlaceLineLook look;
  final ValueChanged<PlaceRef> onTapped;

  /// The words for no place, and what choosing them does.
  final ({String label, VoidCallback onTap})? none;

  @override
  State<PlaceTree> createState() => _PlaceTreeState();
}

class _PlaceTreeState extends State<PlaceTree> {
  // content-fit: about six places are seen at once; the rest scrolls inside, so the form keeps its other fields near
  static const double _listHeight = 320;

  final _search = TextEditingController();

  /// The places the person folded or unfolded, with how they left them.
  final _folds = <PlaceRef, bool>{};

  /// What was chosen when the tree came up: its branches start open and stay so when the tick is taken off.
  late final PlaceChoice _atStart = widget.choice;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Whether [place] shows what is part of it. At the start the sites and floors do, so that the rooms are in sight; a room
  /// or a table only where something in it is chosen.
  bool _isOpen(PlanPlace place) =>
      _folds[place.ref] ??
      (place.kind == PlaceKind.site || place.kind == PlaceKind.level || _atStart.holdsChosen(place));

  /// Hands [ref] to the form, which now has something to save.
  void _tapped(PlaceRef ref) {
    TaskSession.maybeOf(context)?.markChanged();
    widget.onTapped(ref);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final choice = widget.choice;
    final look = widget.look;
    final searching = _search.text.trim().isNotEmpty;
    final lines = searching ? choice.found(_search.text) : choice.lines(open: _isOpen);
    final gone = [
      for (final ref in choice.gone)
        GonePlaceTile(
          key: ValueKey(look.refKey(ref)),
          name: goneName(l10n, ref, name: look.nameOf?.call(ref)),
          onTakeOff: () => _tapped(ref),
        ),
    ];
    if (choice.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [...gone, Text(l10n.placeNoPlaces, key: ValueKey('${look.keyPrefix}-no-places'))],
      );
    }
    final none = widget.none;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.md),
        AppSearchField(
          key: ValueKey('${look.keyPrefix}-search'),
          controller: _search,
          label: l10n.placeSearch,
          onChanged: (_) => setState(() {}),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: _listHeight),
          child: SingleChildScrollView(
            primary: false,
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...gone,
                  if (none != null && !searching)
                    ListTile(
                      key: ValueKey('${look.keyPrefix}-none'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(none.label),
                      selected: choice.chosen.isEmpty,
                      onTap: () {
                        TaskSession.maybeOf(context)?.markChanged();
                        none.onTap();
                      },
                    ),
                  for (final line in lines)
                    PlaceLineTile(
                      key: ValueKey(look.lineKey(line.place)),
                      line: line,
                      several: widget.several,
                      details: [
                        placeKindWord(l10n, line.place.kind),
                        // a hit stands alone: what it is part of is said beside it
                        if (searching)
                          if (choice.plan.above(line.place).firstOrNull case final up?) choice.plan.fullPath(up),
                        if (line.choosable) ?look.note?.call(line.place),
                        if (line.mark == PlaceMark.included)
                          if (choice.includedIn(line.place) case final up?) l10n.placeIncludedIn(up.name),
                      ],
                      onTap: () => _tapped(line.place.ref),
                      onFold: () => setState(() => _folds[line.place.ref] = !line.open),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (lines.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: Text(l10n.placeNoMatch, key: ValueKey('${look.keyPrefix}-no-match')),
          ),
      ],
    );
  }
}
