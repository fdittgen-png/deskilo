// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a business published about itself: in short signs on its entry in a list, to compare it by, and part by part on its
// own page. What it did not publish is unknown, never absent: its entry does not speak of it, its page says so.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/public_workspace.dart';
import 'public_facet_labels.dart';

typedef _Fact = ({String id, IconData sign, String label, String value});

/// The facts [workspace] is compared by; an empty value for one it did not publish.
List<_Fact> _facts(BuildContext context, PublicWorkspace workspace) {
  final l10n = context.l10n;
  String names(List<String>? ids) => [for (final id in ids ?? const <String>[]) publicFacetLabel(l10n, id)].join(', ');
  return [
    (
      id: 'amenities',
      sign: Icons.chair_alt_outlined,
      label: l10n.publicPageFieldAmenities,
      value: names(workspace.amenities),
    ),
    (
      id: 'accessibility',
      sign: Icons.accessible_rounded,
      label: l10n.publicPageFieldAccessibility,
      value: names(workspace.accessibility),
    ),
    (
      id: _hours,
      sign: Icons.schedule_rounded,
      label: l10n.publicPageFieldHours,
      value: workspace.openingHours == null ? '' : publicOpeningHoursLine(context, workspace.openingHours),
    ),
  ];
}

/// The fact of the opening hours, which carries the note on regular hours.
const _hours = 'hours';

/// The facts of a place on its entry, each after its sign: the facilities on one line, which its page has in full, and the
/// rest beside each other where there is room.
class PublicProfileSigns extends StatelessWidget {
  const PublicProfileSigns({super.key, required this.workspace});

  final PublicWorkspace workspace;

  @override
  Widget build(BuildContext context) {
    final [amenities, ...others] = _facts(context, workspace);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (amenities.value.isNotEmpty)
          MeSignLine(
            amenities.sign,
            said: amenities.label,
            child: Text(amenities.value, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        Wrap(
          spacing: MeSpace.s3,
          children: [
            for (final fact in others)
              if (fact.value.isNotEmpty) MeSignLine(fact.sign, said: fact.label, child: Text(fact.value)),
            if (workspace.takesInquiries == true)
              MeSignLine(Icons.forum_outlined, child: Text(context.l10n.publicProfileTakesInquiries)),
          ],
        ),
      ],
    );
  }
}

/// The facts of a place on its own page, a part each.
class PublicProfileFacts extends StatelessWidget {
  const PublicProfileFacts({super.key, required this.workspace});

  final PublicWorkspace workspace;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, plans = workspace.text('plans');
    final parts = [
      (id: 'overview', sign: Icons.info_outline, label: l10n.publicProfileOverview, value: workspace.text('description')),
      ..._facts(context, workspace),
      // #4845 -- the editor's name for this field
      if (plans.isNotEmpty) (id: 'information', sign: Icons.info_outline, label: l10n.portalPlans, value: plans),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final part in parts)
          if (part.value.isNotEmpty) _part(context, part),
        for (final part in parts)
          if (part.value.isEmpty) _unknown(context, l10n, part),
        Padding(
          padding: const EdgeInsets.only(left: MeSpace.s4, top: MeSpace.s3, right: MeSpace.s4),
          child: Text(l10n.publicProfilePublishedInfo, style: _quiet(context)),
        ),
      ],
    );
  }

  TextStyle? _quiet(BuildContext context) =>
      Theme.of(context).textTheme.bodySmall?.copyWith(color: MeTokens.of(context).secondaryText);

  Widget _part(BuildContext context, _Fact part) => Column(
    key: ValueKey('public-profile-${part.id}'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      MeHeading(part.label),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(part.value),
            if (part.id == _hours) Text(context.l10n.publicProfileRegularHours, style: _quiet(context)),
          ],
        ),
      ),
    ],
  );

  /// What the business did not say, in one quiet line.
  Widget _unknown(BuildContext context, AppLocalizations l10n, _Fact part) => MeHeading(
    part.label,
    key: ValueKey('public-profile-${part.id}'),
    end: Text(l10n.discoveryFieldNotPublished, style: _quiet(context)),
  );
}
