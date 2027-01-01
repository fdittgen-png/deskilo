// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The creation wizard's confirmation: what will be created -- the name, the place, the kind of workspace and the
// template with its outline, the functions that come on and stay off and the VAT -- with what a pending creation, the template's region or a refused template offer.
// #4746 -- apart from the onboarding screen's state.
import 'package:flutter/material.dart';

import '../../../../../core/i18n/country_names.dart';
import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../application/creation_intent.dart';
import '../../../domain/business_start_plan.dart';
import '../../../domain/template_outline.dart';
import '../../../domain/workspace_template.dart';
import '../../template_words.dart';
import '../../widgets/business_kind_group.dart';
import '../../widgets/local_setup_views.dart';
import '../../widgets/onboarding_creation.dart';
import '../../widgets/template_region_notice.dart';
import 'onboarding_function_lists.dart';
import 'onboarding_screens.dart';
import 'onboarding_unread_start.dart';
import 'onboarding_work_step.dart' show usualRateText;

/// The last screen of the creation.
class OnboardingConfirmStep extends StatelessWidget {
  const OnboardingConfirmStep({
    super.key,
    required this.intent,
    required this.template,
    required this.plan,
    required this.view,
    required this.actions,
  });

  /// What will be sent.
  final CreationIntent intent;

  /// The template chosen, null for an empty start.
  final WorkspaceTemplate? template;

  /// What the kind and the answers come to; null on an enrolled host, and while the kinds are not read.
  final BusinessStartPlan? plan;

  /// [pendingChanged]: null when no earlier creation is pending; else whether this one differs from it (#1636).
  /// [offerWithoutTemplate]: the template was refused, so creating without it is offered.
  final ({bool busy, bool? pendingChanged, bool offerWithoutTemplate}) view;

  final ({
    ValueChanged<OnboardingScreenId> change,
    VoidCallback retryAsSent,
    ValueChanged<RegionalSuggestion> useRegion,
    VoidCallback createWithoutTemplate,
    Future<TemplateOutline> Function(String templateId) outlineOf,
  }) actions;

  /// The way back to [screen], which holds what the row [named] shows.
  Widget _change(BuildContext context, OnboardingScreenId screen, String named) => TextButton(
    key: ValueKey('onboarding-change-${screen.name}'),
    onPressed: view.busy ? null : () => actions.change(screen),
    child: Text(context.l10n.onboardingChange, semanticsLabel: context.l10n.onboardingChangeNamed(named)),
  );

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
          trailing: _change(context, OnboardingScreenId.name, l10n.onboardingStepName),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.public),
          title: Text(localizedCountryName(l10n, intent.countryCode)),
          subtitle: Text('${intent.currencyCode.trim().toUpperCase()} · ${intent.timezone.trim()}'),
          trailing: _change(context, OnboardingScreenId.where, l10n.onboardingStepWhere),
        ),
        if (intent.start.kind case final kind?)
          ListTile(
            key: const ValueKey('onboarding-confirm-kind'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.storefront_outlined),
            title: Text(businessKindNameOrCode(l10n, kind.code)),
            subtitle: intent.start.moreKinds.isEmpty
                ? null
                : Text([for (final k in intent.start.moreKinds) businessKindNameOrCode(l10n, k.code)].join(', ')),
            trailing: _change(context, OnboardingScreenId.kind, l10n.onboardingStepKind),
          ),
        // What the person chose stands with their other answers, before what follows from them.
        if (template != null) ListTile(
          key: const ValueKey('onboarding-confirm-template'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.grid_view_outlined),
          title: Text(templateName(l10n, template)),
          subtitle: Text([
            templateCounts(l10n, template),
            if (template.carriesConfiguration) l10n.libraryCarriesSettings,
          ].join(' · ')),
          trailing: _change(context, OnboardingScreenId.plan, l10n.onboardingStepStart),
        ),
        if (template == null && intent.templateId != null)
          OnboardingUnreadStart(change: _change(context, OnboardingScreenId.plan, l10n.onboardingStepStart)),
        // Directly beneath the configuration: "a template never carries them" speaks of the row above.
        if (template != null) TemplateLocalNeedsView(templateId: template.id),
        if (template != null)
          TemplateRegionNotice(
            suggestion: template.regional,
            countryCode: intent.countryCode,
            currencyCode: intent.currencyCode,
            timezone: intent.timezone,
            enabled: !view.busy,
            onUse: () => actions.useRegion(template.regional),
          ),
        CreationSummary(shape: intent.shape),
        if (plan case final plan?) ..._planRows(context, plan),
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

  /// The place in VAT and the two lists of functions of [plan].
  List<Widget> _planRows(BuildContext context, BusinessStartPlan plan) {
    final l10n = context.l10n;
    final tax = plan.start.tax;
    final rate = usualRateText(context, tax?.rates ?? const []);
    return [
      if (tax != null)
        ListTile(
          key: const ValueKey('onboarding-confirm-vat'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.percent),
          title: Text(rate == null ? l10n.onboardingNoVat : l10n.onboardingUsualVatRate(rate)),
        ),
      if (plan.comesOn.isNotEmpty)
        OnboardingFunctionList(
          id: 'on', title: l10n.businessKindComesOn, icon: Icons.check, features: plan.comesOn, answered: plan.answered),
      const SizedBox(height: AppSpacing.lg),
      if (plan.staysOff.isNotEmpty)
        OnboardingFunctionList(
          id: 'off', title: l10n.onboardingStaysOff, icon: Icons.remove, features: plan.staysOff, answered: plan.answered),
      const SizedBox(height: AppSpacing.md),
    ];
  }
}
