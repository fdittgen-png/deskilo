// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/workspace_feature.dart';
import '../feature_names.dart';

/// Before [features] are switched on: everything that comes on with them ([needs]) in one sentence, and one yes for all
/// of it. True only when the person confirms; without anything to bring along there is no question.
Future<bool> confirmFeaturesNeeded(
  BuildContext context, {
  required List<WorkspaceFeature> features,
  required List<WorkspaceFeature> needs,
}) async {
  if (needs.isEmpty) return true;
  final l10n = context.l10n;
  String names(List<WorkspaceFeature> of) => of.map((f) => featureName(l10n, f)).join(', ');
  final yes = await showAppDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('feature-switch-on-dialog'),
      scrollable: true,
      title: Text(l10n.featureSwitchOnTitle(names(features))),
      content: Text(
        l10n.featureSwitchOnNeeds(names(features), names(needs), features.length + needs.length),
      ),
      actions: [
        TextButton(
          key: const ValueKey('feature-switch-on-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('feature-switch-on-confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.processSwitchOn),
        ),
      ],
    ),
  );
  return yes ?? false;
}
