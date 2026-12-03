// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/kit/kit_card.dart';
import '../../workspace/presentation/business_kind_names.dart';
import '../domain/place_summary.dart';
import '../domain/public_workspace.dart';
import 'public_profile_facts.dart';
import 'public_profile_image.dart';
import 'public_service_line.dart';
import 'saved_place_button.dart';

/// How many published services a card names; the page lists them all.
const int _servicesShown = 3;

/// One listed space: its name, its place, what it offers, and three
/// separate actions (Bookmark, View, Locate on map). The card itself is
/// not tappable: no interactive surface encloses the buttons, so the
/// keyboard and a screen reader walk the text and then the actions, row
/// after row, in the order the list shows them.
class DirectoryRow extends StatelessWidget {
  const DirectoryRow({
    super.key,
    required this.workspace,
    required this.selected,
    required this.onView,
    required this.onLocate,
  });

  final PublicWorkspace workspace;

  /// The same selection as the map's pin.
  final bool selected;
  final VoidCallback onView;
  final VoidCallback onLocate;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final w = workspace;
    final id = '${w.source}/${w.id}';
    // The town and the kind, when the space published them -- never the host
    // it is served from. #3554 — the business's kind (its primary one this
    // app can name); the legal form only from an installation that
    // publishes no kind.
    final kind =
        w.kinds.map((code) => businessKindLabel(l, code)).nonNulls.firstOrNull ??
        switch (PublicHostType.fromWire(w.text('host_type'))) {
          PublicHostType.association => l.portalAssociation,
          PublicHostType.company => l.portalCompany,
          PublicHostType.person => '',
        };
    final place = [
      cityOfAddress(w.text('address')),
      kind,
    ].where((part) => part.isNotEmpty).join(' · ');
    // #3554 — up to three published services, each in its own currency,
    // named, with its tax word: never a "from" price across them.
    final format = personalFormatOf(context);
    final services = [
      for (final s in w.services.take(_servicesShown))
        publicServiceLine(
          l,
          s,
          format.moneyNamed(s.currency).formatMinor(s.priceMinor),
        ),
    ];
    final description = w.text('description');
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      key: ValueKey('directory-row-$id'),
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: AppRadius.xlAll,
          border: selected
              ? Border.all(color: theme.colorScheme.primary, width: 2)
              : null,
        ),
        child: KitCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MergeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PublicProfileImage(workspace: w, compact: true),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(w.name, style: theme.textTheme.titleMedium),
                          if (place.isNotEmpty) Text(place, style: muted),
                          for (final line in services) Text(line),
                          if (description.isNotEmpty)
                            Text(description, maxLines: 2, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              PublicProfileFacts(workspace: w, compact: true),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SavedPlaceButton(workspace: w, iconOnly: true),
                  FilledButton.tonalIcon(
                    key: ValueKey('directory-view-$id'),
                    icon: const Icon(Icons.arrow_forward),
                    label: Text(l.discoveryView),
                    onPressed: onView,
                  ),
                  IconButton(
                    key: ValueKey('directory-locate-$id'),
                    tooltip: l.directoryLocate,
                    icon: const Icon(Icons.location_on_outlined),
                    onPressed: onLocate,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
