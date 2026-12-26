// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3554 — a business's page lists the services it published, grouped by
// category in the order the business gave them, each with its duration,
// its price in its own currency (named: the page is a personal surface)
// and what that price means for tax. Nothing is added up or compared.
// Where the business takes inquiries, a service opens one that names it.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../domain/public_workspace.dart';
import 'public_service_line.dart';

/// The services by category: categories in the order their first service
/// appears, the services without one last.
@visibleForTesting
List<({String? category, List<(int, PublicService)> services})>
publicServiceGroups(List<PublicService> services) {
  final groups = <String?, List<(int, PublicService)>>{};
  for (final (i, s) in services.indexed) {
    final category = s.category?.trim();
    (groups[category == null || category.isEmpty ? null : category] ??= []).add(
      (i, s),
    );
  }
  final uncategorised = groups.remove(null);
  return [
    for (final MapEntry(:key, :value) in groups.entries)
      (category: key, services: value),
    if (uncategorised != null) (category: null, services: uncategorised),
  ];
}

class PublicServicesSection extends StatelessWidget {
  const PublicServicesSection({super.key, required this.services, required this.hue, this.onAsk});

  final List<PublicService> services;

  /// The colour of the business whose services they are.
  final Color hue;

  /// Opens an inquiry naming the service; null where none can be sent.
  final void Function(PublicService service)? onAsk;

  @override
  Widget build(BuildContext context) {
    if (services.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n, format = personalFormatOf(context);
    final groups = publicServiceGroups(services);
    final onAsk = this.onAsk;
    return Column(
      key: const ValueKey('public-workspace-services'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeHeading(l10n.placeServicesTitle),
        for (final group in groups) ...[
          if (groups.length > 1 || group.category != null)
            Padding(
              padding: const EdgeInsets.only(left: MeSpace.s4, top: MeSpace.s2, right: MeSpace.s4),
              child: Text(
                group.category ?? l10n.placeServicesOther,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(color: MeTokens.of(context).secondaryText),
              ),
            ),
          for (final (i, s) in group.services)
            _ServiceRow(
              key: ValueKey('public-workspace-service-$i'),
              index: i,
              service: s,
              hue: hue,
              terms: publicServiceTerms(
                l10n,
                s,
                publicServicePrice(l10n, s, format.moneyNamed(s.currency).formatMinor),
              ),
              onAsk: onAsk == null ? null : () => onAsk(s),
            ),
        ],
      ],
    );
  }
}

/// One service: plain text, or, where an inquiry can be sent, a control of
/// at least 48 dp with its "Ask" affordance, named for assistive technology
/// by what it does ("Ask about Relaxing massage").
class _ServiceRow extends StatelessWidget {
  const _ServiceRow({
    super.key,
    required this.index,
    required this.service,
    required this.hue,
    required this.terms,
    this.onAsk,
  });

  final int index;
  final PublicService service;
  final Color hue;
  final String terms;
  final VoidCallback? onAsk;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, onAsk = this.onAsk;
    final tile = MeEntry(
      key: ValueKey('public-workspace-service-ask-$index'),
      title: service.name,
      hue: hue,
      lines: [Text(terms)],
      corner: onAsk == null
          ? null
          : Text(
              l10n.placeServiceAskShort,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(color: MeTokens.of(context).accent),
            ),
      onTap: onAsk,
    );
    if (onAsk == null) return tile;
    return Semantics(
      container: true,
      button: true,
      label: l10n.placeServiceAsk(service.name),
      hint: terms,
      // recorder-key-exempt: the row's action for assistive technology; the tile carries the key
      onTap: onAsk,
      excludeSemantics: true,
      child: tile,
    );
  }
}
