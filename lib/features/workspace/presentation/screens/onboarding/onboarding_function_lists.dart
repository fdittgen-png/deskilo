// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Comes on" and "Stays off" on the last screen of the creation: the functions by name, to read, not to tick.
import 'package:flutter/material.dart';

import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../domain/workspace_feature.dart';
import '../../feature_names.dart';

/// One list of functions with its title: at most eight lines, the rest behind "Show all".
class OnboardingFunctionList extends StatefulWidget {
  const OnboardingFunctionList({
    required this.id,
    required this.title,
    required this.icon,
    required this.features,
    super.key,
  });

  /// 'on' or 'off': the keys start with `onboarding-functions-<id>`.
  final String id;
  final String title;
  final IconData icon;
  final List<WorkspaceFeature> features;

  @override
  State<OnboardingFunctionList> createState() => _OnboardingFunctionListState();
}

class _OnboardingFunctionListState extends State<OnboardingFunctionList> {
  /// The lines shown before "Show all".
  static const _lines = 8;

  /// Whether the person asked for every line.
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final OnboardingFunctionList(:id, :title, :icon, :features) = widget;
    return Column(
      key: ValueKey('onboarding-functions-$id'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleSmall)),
        for (final f in _all ? features : features.take(_lines))
          Row(
            key: ValueKey('onboarding-functions-$id-${f.name}'),
            spacing: AppSpacing.sm,
            children: [
              ExcludeSemantics(child: Icon(icon, size: 20)),
              Expanded(child: Text(featureName(l10n, f))),
            ],
          ),
        if (!_all && features.length > _lines)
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
