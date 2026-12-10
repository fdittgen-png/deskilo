// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735, #2833 -- the platform owner's switches for the installation's own features: what the installation offers
// every person (the personal shell, the search of the businesses' availability), which no business decides. Each row is the feature's own name and
// description; switching it reads the installation's flags again, so every screen follows.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../domain/installation_features.dart';
import '../../providers/instance_providers.dart';
import '../feature_copy.dart';
import '../feature_names.dart';

/// Opens the installation's own feature switches.
Future<void> showInstallationFeaturesSheet(BuildContext context) =>
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const InstallationFeaturesSheet(),
    );

@visibleForTesting
class InstallationFeaturesSheet extends ConsumerWidget {
  const InstallationFeaturesSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AsyncReadBody<Map<String, bool>>(
      value: ref.watch(installationFeaturesProvider),
      onRetry: () => ref.invalidate(installationFeaturesProvider),
      data: (served) => ListView(
        key: const ValueKey('installation-features'),
        shrinkWrap: true,
        padding: AppSpacing.lgAll,
        children: [
          Text(
            l10n.installationFeaturesTitle,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.installationFeaturesIntro),
          const SizedBox(height: AppSpacing.md),
          for (final feature in installationFeatures)
            SwitchListTile(
              key: ValueKey('installation-feature-${feature.dbKey}'),
              contentPadding: EdgeInsets.zero,
              title: Text(featureName(l10n, feature)),
              subtitle: Text(featureDescription(l10n, feature)),
              value: installationFeatureOn(served, feature),
              onChanged: (on) => runGuarded(
                context,
                domain: 'instance',
                message: 'installation feature switch failed',
                errorText: l10n.commonSaveFailed,
                action: () => ref.read(switchInstallationFeatureProvider)(
                  feature,
                  on: on,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
