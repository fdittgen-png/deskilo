// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Comes on" and "Stays off" on the last screen of the creation: the functions by name, to read, not to tick.
import 'package:flutter/material.dart';

import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../domain/workspace_feature.dart';
import '../../feature_names.dart';

/// One list of functions with its title: what the person spoke about, at most eight lines, or the first three where that
/// is nothing; the rest behind "Show all".
class OnboardingFunctionList extends StatefulWidget {
  const OnboardingFunctionList({
    required this.id,
    required this.title,
    required this.icon,
    required this.features,
    required this.answered,
    super.key,
  });

  /// 'on' or 'off': the keys start with `onboarding-functions-<id>`.
  final String id;
  final String title;
  final IconData icon;
  final List<WorkspaceFeature> features;

  /// The functions that come from an answer; [features] begins with those of this list.
  final Set<WorkspaceFeature> answered;

  @override
  State<OnboardingFunctionList> createState() => _OnboardingFunctionListState();
}

class _OnboardingFunctionListState extends State<OnboardingFunctionList> {
  /// The most lines before "Show all", and how many there are where nobody spoke about any function of the list.
  static const _most = 8, _unasked = 3;

  /// Whether the person asked for every line.
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final OnboardingFunctionList(:id, :title, :icon, :features, :answered) = widget;
    final spokenOf = features.where(answered.contains).take(_most);
    final short = spokenOf.isEmpty ? features.take(_unasked) : spokenOf;
    return Column(
      key: ValueKey('onboarding-functions-$id'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleSmall)),
        for (final f in _all ? features : short)
          Row(
            key: ValueKey('onboarding-functions-$id-${f.name}'),
            spacing: AppSpacing.sm,
            children: [
              ExcludeSemantics(child: Icon(icon, size: 20)),
              Expanded(child: Text(featureName(l10n, f))),
            ],
          ),
        if (!_all && features.length > short.length)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: ValueKey('onboarding-functions-$id-all'),
              onPressed: () => setState(() => _all = true),
              child: Text(l10n.onboardingShowAllFunctions(features.length)),
            ),
          ),
      ],
    );
  }
}
