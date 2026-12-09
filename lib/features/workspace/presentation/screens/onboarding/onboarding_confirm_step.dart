// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The creation wizard's confirmation: what will be created -- the name, the place, the kind of workspace and the
// template with its outline -- with what a pending creation, the template's region or a refused template offer.
// #4746 -- apart from the onboarding screen's state.
import 'package:flutter/material.dart';

import '../../../../../core/i18n/country_names.dart';
import '../../../../../core/l10n/context_l10n.dart';
import '../../../application/creation_intent.dart';
import '../../../domain/template_outline.dart';
import '../../../domain/workspace_template.dart';
import '../../widgets/local_setup_views.dart';
import '../../widgets/onboarding_creation.dart';
import '../../widgets/template_picker.dart';
import '../../widgets/template_region_notice.dart';

class OnboardingConfirmStep extends StatelessWidget {
  const OnboardingConfirmStep({
    super.key,
    required this.intent,
    required this.template,
    required this.view,
    required this.actions,
  });

  /// What will be sent.
  final CreationIntent intent;

  /// The template chosen, null for an empty start.
  final WorkspaceTemplate? template;

  /// [pendingChanged]: null when no earlier creation is pending; else whether this one differs from it (#1636).
  /// [templatesResolved]: false when no list arrived and nobody chose (#1660). [offerWithoutTemplate]: the
  /// template was refused, so creating without it is offered.
  final ({bool busy, bool? pendingChanged, bool templatesResolved, bool offerWithoutTemplate}) view;

  final ({
    VoidCallback retryAsSent,
    ValueChanged<RegionalSuggestion> useRegion,
    VoidCallback createWithoutTemplate,
    Future<TemplateOutline> Function(String templateId) outlineOf,
  }) actions;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final template = this.template;
    final pendingChanged = view.pendingChanged;
    return Column(
      key: const ValueKey('onboarding-confirm'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (pendingChanged != null)
          CreationPendingBanner(changed: pendingChanged, onRetryAsSent: actions.retryAsSent),
        Text(l10n.onboardingConfirmIntro, style: Theme.of(context).textTheme.titleMedium),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.business_outlined),
          title: Text(intent.name.trim()),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.public),
          title: Text(localizedCountryName(l10n, intent.countryCode)),
          subtitle: Text('${intent.currencyCode.trim().toUpperCase()} · ${intent.timezone.trim()}'),
        ),
        if (template != null)
          TemplateRegionNotice(
            suggestion: template.regional,
            countryCode: intent.countryCode,
            currencyCode: intent.currencyCode,
            timezone: intent.timezone,
            enabled: !view.busy,
            onUse: () => actions.useRegion(template.regional),
          ),
        if (template != null) TemplateLocalNeedsView(templateId: template.id),
        CreationSummary(shape: intent.shape),
        // #1660 — no list arrived and nobody chose: say so.
        if (!view.templatesResolved) const TemplatesFailedNotice(),
        ListTile(
          key: const ValueKey('onboarding-confirm-template'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.grid_view_outlined),
          title: Text(template?.name ?? (l10n.onboardingStartEmpty)),
          subtitle: template == null
              ? null
              : Text([
                  l10n.libraryCounts(template.counts.levels, template.counts.desks, template.counts.seats),
                  if (template.carriesConfiguration) l10n.libraryCarriesSettings,
                ].join(' · ')),
        ),
        if (template != null)
          FutureBuilder<TemplateOutline>(
            future: actions.outlineOf(template.id),
            builder: (context, snap) => TemplateOutlineView(outline: snap.data),
          ),
        if (view.offerWithoutTemplate)
          OutlinedButton(
            key: const ValueKey('onboarding-create-without-template'),
            onPressed: view.busy ? null : actions.createWithoutTemplate,
            child: Text(l10n.onboardingCreateWithoutTemplate),
          ),
      ],
    );
  }
}
