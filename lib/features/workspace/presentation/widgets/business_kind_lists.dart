// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What one yes to a kind of business changes: the functions that come on and those that go off, a box each, what the
// country does not have yet, and what stays on although the kind does not name it.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/country_names.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/business_kind_choice.dart';
import '../../domain/feature_lifecycle.dart';
import '../../domain/workspace_feature.dart';
import '../../providers/workspace_tax_reference.dart';
import '../feature_names.dart';
import 'feature_maturity_badge.dart';

/// The names of [features], in their order.
List<String> _names(AppLocalizations l10n, List<WorkspaceFeature> features) => [
  for (final f in features) featureName(l10n, f),
];

/// [names] inside a sentence: "A, B and C".
String _inSentence(AppLocalizations l10n, List<String> names) => names.length < 2
    ? names.join()
    : l10n.businessKindListAnd(names.take(names.length - 1).join(', '), names.last);

/// The lists of the kind sheet for [choice]; [onChanged] runs after a press on a box.
class BusinessKindLists extends StatelessWidget {
  const BusinessKindLists({required this.choice, required this.onChanged, super.key});

  final BusinessKindChoice choice;
  final VoidCallback onChanged;

  /// The least width of a column, before the person's text size.
  static const double _columnWidth = 240;

  /// Presses the box of [f] with [toggle], and draws the sheet again.
  void _pressed(void Function(WorkspaceFeature) toggle, WorkspaceFeature f) {
    toggle(f);
    onChanged();
  }

  /// What the last press moved besides its own box.
  String? _effectText(AppLocalizations l10n) {
    final effect = choice.effect;
    if (effect == null) return null;
    final feature = featureName(l10n, effect.feature);
    final others = _names(l10n, effect.others).join(', ');
    return switch ((effect.comesOn, effect.ticked)) {
      (true, true) => l10n.businessKindBrings(feature, others),
      (true, false) => l10n.businessKindFallsWith(feature, others),
      (false, true) => l10n.businessKindGoesWith(feature, others),
      (false, false) => l10n.businessKindStaysWith(feature, others),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final proposal = choice.proposal;
    final asks = choice.asksFirst;
    final stays = choice.staysOn;
    final beta = choice.comesOn.any((f) => featureAssessmentOf(f).maturity == FeatureMaturity.beta);
    final on = _FeatureList(
      id: 'on',
      title: l10n.businessKindComesOn,
      features: choice.comesOn,
      ticked: choice.comes,
      onPressed: (f) => _pressed(choice.toggleComing, f),
    );
    final off = _FeatureList(
      id: 'off',
      title: l10n.businessKindGoesOff,
      features: choice.goesOff,
      ticked: choice.goes,
      onPressed: (f) => _pressed(choice.toggleGoing, f),
    );
    final lists = [
      if (on.features.isNotEmpty) on,
      if (off.features.isNotEmpty) off,
    ];
    final consent = _FeatureList(
      id: 'consent',
      title: l10n.businessKindConsentTitle,
      features: asks,
      ticked: choice.comes,
      onPressed: (f) => _pressed(choice.toggleComing, f),
      nameOf: (f) => l10n.featureOptInStage(
        featureName(l10n, f),
        featureMaturityLabel(l10n, featureAssessmentOf(f).maturity),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        // a profile naming functions this app does not know is explained and never applied
        if (!proposal.applicable)
          Text(
            l10n.unknownWireKindFeatures(proposal.unknownKeys.length),
            key: const ValueKey('business-kind-unknown-features'),
          ),
        if (proposal.isEmpty) Text(l10n.businessKindNoChange, key: const ValueKey('business-kind-no-change')),
        if (!proposal.isEmpty) _CountryNote(choice: choice),
        if (beta) Text(l10n.businessKindBetaOnce, key: const ValueKey('business-kind-beta')),
        if (lists.isNotEmpty)
          LayoutBuilder(
            builder: (context, box) {
              final column = MediaQuery.textScalerOf(context).scale(_columnWidth);
              if (box.maxWidth < 2 * column + AppSpacing.lg) {
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpacing.lg, children: lists);
              }
              return Row(
                key: const ValueKey('business-kind-columns'),
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.lg,
                children: [
                  for (final list in lists) Expanded(child: FocusTraversalGroup(child: list)),
                ],
              );
            },
          ),
        if (asks.isNotEmpty) ...[consent, Text(l10n.businessKindConsentLater)],
        if (_effectText(l10n) case final text?)
          Semantics(
            liveRegion: true,
            child: Text(text, key: const ValueKey('business-kind-effect')),
          ),
        if (stays.isNotEmpty && !proposal.isEmpty)
          Column(
            key: const ValueKey('business-kind-stays-on'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(l10n.businessKindStaysOn, style: Theme.of(context).textTheme.titleSmall),
              ),
              const FormGap.small(),
              Text(_names(l10n, stays).join(', ')),
            ],
          ),
      ],
    );
  }
}

/// One list of functions with its heading, a box each.
class _FeatureList extends StatelessWidget {
  const _FeatureList({
    required this.id,
    required this.title,
    required this.features,
    required this.ticked,
    required this.onPressed,
    this.nameOf,
  });

  /// 'on', 'off' or 'consent': the keys start with `business-kind-<id>`.
  final String id;
  final String title;
  final List<WorkspaceFeature> features;
  final bool Function(WorkspaceFeature) ticked;
  final void Function(WorkspaceFeature) onPressed;

  /// The words of a box, when they are more than the function's name.
  final String Function(WorkspaceFeature)? nameOf;

  @override
  Widget build(BuildContext context) => Column(
    key: ValueKey('business-kind-$id'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleSmall)),
      for (final f in features)
        CheckboxListTile(
          key: ValueKey('business-kind-$id-${f.name}'),
          value: ticked(f),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: Text(nameOf?.call(f) ?? featureName(context.l10n, f)),
          onChanged: (_) => onPressed(f),
        ),
    ],
  );
}

/// What the business's country does not have yet, said before the yes: the till the kind proposes, and the national channel
/// its invoices wait for. Nothing where the country has both, or while its rules are being read.
class _CountryNote extends ConsumerWidget {
  const _CountryNote({required this.choice});

  final BusinessKindChoice choice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final code = choice.workspace.countryCode.trim().toUpperCase();
    final country = localizedCountryName(l10n, code);
    final channelMissing =
        watchWorkspaceTaxReference(ref)?.nationalChannelCountries().contains(code) ?? false;
    final works = _names(l10n, choice.worksWithoutInvoices);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        if (choice.proposal.notInCountry.isNotEmpty)
          Text(l10n.businessKindNoTill(country), key: const ValueKey('business-kind-no-till')),
        if (channelMissing && choice.writesInvoices)
          Text(
            [
              if (works.isNotEmpty) l10n.businessKindWorksHere(works.length, _inSentence(l10n, works)),
              l10n.businessKindInvoicesWait(country),
            ].join(' '),
            key: const ValueKey('business-kind-no-channel'),
          ),
      ],
    );
  }
}
