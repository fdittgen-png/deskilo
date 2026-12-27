// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The field of a form that asks for a place of the plan. It reads the plan itself and says when that takes time or fails.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../help/help_dot.dart';
import '../../l10n/context_l10n.dart';
import '../../places/place_choice.dart';
import '../../places/plan_places.dart';
import '../../places/plan_places_provider.dart';
import '../../state/settled_value.dart';
import '../async_read_body.dart';
import '../form_choice_controls.dart';
import '../picked_field.dart';
import 'place_tree.dart';
import 'place_words.dart';

/// The places of the open business, handed to [builder] once they are read. A failed read is said, with Try again.
class PlanPlacesRead extends ConsumerWidget {
  const PlanPlacesRead({required this.builder, this.retryKey, super.key});

  final Widget Function(PlanPlaces plan) builder;

  /// The key of Try again, for a form that names its own.
  final Key? retryKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncReadBody<PlanPlaces>.part(
    value: ref.watch(planPlacesProvider).settledRead,
    onRetry: () => ref.invalidate(planPlacesProvider),
    retryKey: retryKey,
    data: builder,
  );
}

/// One place of [kinds], or none where [noneLabel] names that choice: a field that shows what is chosen and opens the tree
/// under itself.
class PlaceChoiceField extends StatefulWidget {
  const PlaceChoiceField({
    required this.look,
    required this.label,
    required this.kinds,
    required this.chosen,
    required this.onChanged,
    this.offers,
    this.noneLabel,
    this.unchosenText,
    this.problemKey,
    this.retryKey,
    this.hiddenWhenEmpty = false,
    super.key,
  });

  /// The keys of the field: its control has the start itself, "PREFIX".
  final PlaceLineLook look;
  final String label;
  final Set<PlaceKind> kinds;

  /// Which places of [kinds] the form takes; null takes them all.
  final bool Function(PlanPlace place)? offers;
  final PlaceRef? chosen;

  /// Gives the place chosen, or null for none.
  final ValueChanged<PlanPlace?> onChanged;

  /// The words for no place; null where the form needs one.
  final String? noneLabel;

  /// What the field says while the form gives no place, where that is something else than none; null says [noneLabel].
  final String? unchosenText;

  /// The key the form reports this field's problem under.
  final String? problemKey;
  final Key? retryKey;

  /// Whether the field is left out while there is nothing to choose: for a question most businesses without a plan never
  /// have.
  final bool hiddenWhenEmpty;

  @override
  State<PlaceChoiceField> createState() => _PlaceChoiceFieldState();
}

class _PlaceChoiceFieldState extends State<PlaceChoiceField> {
  bool _open = false;

  /// Closes the tree and tells the form what is chosen now.
  void _choose(PlanPlace? place) {
    setState(() => _open = false);
    widget.onChanged(place);
  }

  @override
  Widget build(BuildContext context) =>
      PlanPlacesRead(retryKey: widget.retryKey, builder: (plan) => _field(context, plan));

  /// The field over the places of [plan], with the tree under it while it is open.
  Widget _field(BuildContext context, PlanPlaces plan) {
    final chosen = widget.chosen;
    final choice = PlaceChoice(plan: plan, kinds: widget.kinds, offers: widget.offers, chosen: [?chosen]);
    if (widget.hiddenWhenEmpty && choice.isEmpty && chosen == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PickedField(
          controlKey: widget.look.keyPrefix,
          label: widget.label,
          text: chosen == null
              ? widget.unchosenText ?? widget.noneLabel ?? ''
              : placeText(context.l10n, plan, chosen, name: widget.look.nameOf?.call(chosen)),
          icon: _open ? Icons.expand_less : Icons.expand_more,
          fieldKey: widget.problemKey,
          onPick: () => setState(() => _open = !_open),
        ),
        if (_open)
          PlaceTree(
            choice: choice,
            several: false,
            look: widget.look,
            none: switch (widget.noneLabel) {
              final label? => (label: label, onTap: () => _choose(null)),
              null => null,
            },
            // a place that left the plan can only be taken off
            onTapped: (ref) => _choose(plan[ref]),
          ),
      ],
    );
  }
}

/// Several places of [kinds], each with a tick in the tree.
class PlacesChoiceField extends StatelessWidget {
  const PlacesChoiceField({
    required this.look,
    required this.label,
    required this.kinds,
    required this.chosen,
    required this.insideChosen,
    required this.onChanged,
    this.problemKey,
    this.helpAnchor,
    this.below,
    super.key,
  });

  final PlaceLineLook look;
  final String label;
  final Set<PlaceKind> kinds;
  final List<PlaceRef> chosen;

  /// Whether a place inside a chosen one may be chosen too. Off, a chosen place takes in all that is part of it, and ticking
  /// it takes the ticks inside it away.
  final bool insideChosen;

  /// Gives all that is chosen after a tick.
  final ValueChanged<List<PlaceRef>> onChanged;

  /// The key the form reports this field's problem under.
  final String? problemKey;

  /// The section of the guide the help symbol beside the label opens; without one there is no symbol.
  final String? helpAnchor;

  /// What the form asks of the chosen places, under the tree.
  final Widget Function(PlanPlaces plan)? below;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(child: Text(label, style: Theme.of(context).textTheme.titleSmall)),
          if (helpAnchor case final anchor?) HelpDot(label, anchor: anchor),
        ],
      ),
      PlanPlacesRead(
        retryKey: ValueKey('${look.keyPrefix}-retry'),
        builder: (plan) {
          final choice = PlaceChoice(plan: plan, kinds: kinds, chosen: chosen, insideChosen: insideChosen);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PlaceTree(
                choice: choice,
                several: true,
                look: look,
                onTapped: (ref) => onChanged(choice.toggled(ref)),
              ),
              ?below?.call(plan),
            ],
          );
        },
      ),
      if (problemKey case final key?) FieldProblem(fieldKey: key),
    ],
  );
}
