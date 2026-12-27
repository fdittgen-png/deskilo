// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The places of a lease: their choice in its form, their lines on its page, and the words for one that was refused.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/places/plan_places.dart';
import '../../../../core/places/plan_places_provider.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/place_choice/place_choice_field.dart';
import '../../../../core/ui/place_choice/place_tree.dart';
import '../../../../core/ui/place_page_button.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/lease_places.dart';
import '../../domain/premises_lease.dart';
import '../../providers/business_day_provider.dart';
import 'lease_date_button.dart';
import 'premises_lease_fields.dart';

/// The key a problem with the places is reported under.
const leasePlacesField = 'places';

/// Why a place was refused, with the names and the days the refusal carries.
String leasePlaceRefusalText(BuildContext context, LeasePlaceRefusal refusal) {
  final l10n = context.l10n;
  final days = appFormatOf(context).dates(DateShape.date);
  final from = refusal.from == null ? '' : days.format(refusal.from!);
  return switch (refusal.problem) {
    LeasePlaceProblem.partOf => l10n.leasePlacePartOf(refusal.name, refusal.other),
    LeasePlaceProblem.twice => l10n.leasePlaceTwice(refusal.name),
    LeasePlaceProblem.covered when refusal.to != null =>
      l10n.leasePlaceCoveredUntil(refusal.name, refusal.lease, from, days.format(refusal.to!)),
    LeasePlaceProblem.covered => l10n.leasePlaceCovered(refusal.name, refusal.lease, from),
    LeasePlaceProblem.beforeStart => l10n.leasePlaceBeforeStart(refusal.name, from),
    LeasePlaceProblem.beforeFrom => l10n.leasePlaceBeforeFrom(refusal.name, from),
    LeasePlaceProblem.unknown => l10n.leasePlaceUnknown,
  };
}

/// The days of [place] in words, or null where they are those of the lease that starts on [startsOn].
String? _placeDays(BuildContext context, LeasePlace place, DateTime? startsOn) {
  return leaseDaysText(context, place.from == startsOn ? null : place.from, place.to);
}

/// The days [first] to [last] in words, either left out where it says nothing; null without both.
String? leaseDaysText(BuildContext context, DateTime? first, DateTime? last) {
  final l10n = context.l10n;
  final days = appFormatOf(context).dates(DateShape.date);
  final from = first == null ? null : days.format(first);
  final to = last == null ? null : days.format(last);
  return switch ((from, to)) {
    (null, null) => null,
    (final from?, null) => l10n.leasePlaceFrom(from),
    (null, final to?) => l10n.leasePlaceUntil(to),
    (final from?, final to?) => l10n.leasePlaceFromTo(from, to),
  };
}

/// The choice of the places a lease covers. While the lease does not run they are covered from its start. On a running one a
/// new place is covered from today, and one that leaves is kept until the last day the person gives.
class LeasePlacesFields extends ConsumerWidget {
  const LeasePlacesFields({required this.fields, required this.onChoice, super.key});

  final LeaseFormFields fields;
  final VoidCallback onChoice;

  /// Whether days are asked for: only while the lease runs.
  bool get _running => fields.lease != null && fields.lease!.status != LeaseStatus.draft;

  /// Whether the lease covered [place] before the form was opened.
  bool _had(LeasePlace place) => fields.lease!.places.any((p) => p.ref == place.ref && p.from == place.from);

  /// Puts [places] in the fields; on a running lease a new one begins after the ones on [plan] it takes the turn of.
  void _put(List<LeasePlace> places, DateTime today, PlanPlaces plan) {
    bool isPartOf(PlaceRef a, PlaceRef b) => plan[a] != null && plan.above(plan[a]!).any((up) => up.ref == b);
    final start = fields.lease?.startsOn;
    fields.places = !_running
        ? places
        : leasePlacesInTurn(
            places,
            earliest: start != null && start.isAfter(today) ? start : today,
            had: _had,
            related: (a, b) => a == b || isPartOf(a, b) || isPartOf(b, a),
          );
  }

  /// Takes over what is ticked now.
  void _ticked(BuildContext context, DateTime today, PlanPlaces plan, List<PlaceRef> chosen) {
    final kept = <LeasePlace>[];
    for (final p in fields.places) {
      final covered = _running && _had(p);
      if (p.to != null || chosen.contains(p.ref)) {
        // a new tick on a place that was to leave takes its last day away
        final stays = p.to != null && chosen.contains(p.ref) && !p.to!.isBefore(today);
        kept.add(stays ? p.until(null) : p);
      } else if (covered) {
        // it leaves today unless the person gives another last day under the choice
        kept.add(p.until(p.from != null && p.from!.isAfter(today) ? p.from : today));
      }
    }
    for (final ref in chosen) {
      if (kept.any((p) => p.ref == ref && p.to == null)) continue;
      final at = plan[ref];
      kept.add(
        LeasePlace(
          kind: ref.kind,
          id: ref.id,
          name: at?.name ?? '',
          path: at == null ? const [] : at.path.split(PlanPlaces.pathMark),
        ),
      );
    }
    _put(kept, today, plan);
    TaskSession.maybeOf(context)?.markChanged();
    onChoice();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final small = Theme.of(context).textTheme.bodySmall;
    final today = ref.read(businessDayProvider);
    final old = fields.lease?.coveredLevels ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PlacesChoiceField(
          look: PlaceLineLook(
            keyPrefix: 'lease-place',
            nameOf: (ref) => fields.places.where((p) => p.ref == ref).firstOrNull?.name,
          ),
          label: l10n.leasePlacesLabel,
          kinds: const {PlaceKind.site, PlaceKind.level, PlaceKind.office, PlaceKind.desk, PlaceKind.seat},
          chosen: [for (final p in fields.places) if (p.to == null) p.ref],
          insideChosen: false,
          problemKey: leasePlacesField,
          helpAnchor: MoneyHelpAnchor.moneyPurchasesLeasePlaces,
          onChanged: (chosen) {
            final plan = ProviderScope.containerOf(context, listen: false).read(planPlacesProvider).value;
            if (plan != null) _ticked(context, today, plan, chosen);
          },
        ),
        const FormGap.small(),
        if (fields.places.isEmpty) Text(l10n.leaseNoPlaces, key: const ValueKey('lease-no-places'), style: small),
        if (_running)
          for (final p in fields.places)
            if (_placeDays(context, p, fields.lease!.startsOn) case final days?)
              Text(l10n.leasePlaceLine(_nameOf(l10n, p), days), key: ValueKey('lease-place-days-${p.id}'), style: small),
        if (_running)
          for (final (n, p) in fields.places.indexed)
            if (p.to case final to? when !to.isBefore(today))
              LeaseDateButton(
                fieldKey: 'lease-place-last-${p.id}',
                label: l10n.leasePlaceLastDay(_nameOf(l10n, p)),
                value: to,
                first: p.from ?? today,
                last: DateTime(today.year + 40),
                onPicked: (d) {
                  final places = [...fields.places]..[n] = p.until(d);
                  final plan = ProviderScope.containerOf(context, listen: false).read(planPlacesProvider).value;
                  plan == null ? fields.places = places : _put(places, today, plan);
                  onChoice();
                },
              ),
        if (old.isNotEmpty) Text(l10n.leaseOldLevels(old), key: const ValueKey('lease-levels'), style: small),
      ],
    );
  }
}

/// How [place] is called: by its path, or as one that left the plan.
String _nameOf(AppLocalizations l10n, LeasePlace place) => place.gone ? l10n.leasePlaceGone : place.pathText;

/// The places of [lease] on its page, with their days where they are not those of the lease.
class LeasePlaceLines extends StatelessWidget {
  const LeasePlaceLines({required this.lease, super.key});

  final PremisesLease lease;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.leasePlacesLabel, style: Theme.of(context).textTheme.labelLarge),
        if (lease.places.isEmpty) Text(l10n.leaseNoPlaces, key: ValueKey('lease-no-places-${lease.id}')),
        for (final p in lease.places)
          Row(
            children: [
              Expanded(
                child: Text(
                  switch (_placeDays(context, p, lease.startsOn)) {
                    final days? => l10n.leasePlaceLine(_nameOf(l10n, p), days),
                    null => _nameOf(l10n, p),
                  },
                  key: ValueKey('lease-place-${lease.id}-${p.id}'),
                ),
              ),
              // a place that left the plan has no name any more, and no page
              if (p.name.isNotEmpty)
                PlacePageButton(
                  key: ValueKey('lease-place-page-${lease.id}-${p.id}'),
                  place: p.ref,
                  name: p.name,
                  signOnly: true,
                  onLeave: () => Navigator.of(context).popUntil((route) => route.settings is Page || route.isFirst),
                ),
            ],
          ),
        if (lease.coveredLevels.isNotEmpty) Text(l10n.leaseOldLevels(lease.coveredLevels)),
      ],
    );
  }
}
