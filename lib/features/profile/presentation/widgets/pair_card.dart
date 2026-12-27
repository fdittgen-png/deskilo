// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/ui/me_kit/me_entry.dart';
import '../../../../core/ui/me_kit/me_source_chip.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../workspace/domain/workspace.dart';
import '../../../workspace/presentation/widgets/workspace_avatar.dart';

/// #987 — a workspace and its twin as ONE card: the name once, two
/// choices (test and real) to switch sides, the active side marked. The
/// couple is the unit the owner thinks in; two unrelated entries were
/// two chances to bill real people from the wrong one.
class WorkspacePairCard extends StatelessWidget {
  /// The icon of one side of a pair, and of a business that stands alone beside the pairs.
  static Widget faceOf(Workspace side) => WorkspaceAvatar(workspace: side);

  const WorkspacePairCard({
    super.key,
    required this.dev,
    required this.prod,
    required this.activeId,
    required this.onSelect,
    this.roleLabel,
  });

  final Workspace dev;
  final Workspace prod;
  final String? activeId;
  final Future<void> Function(String workspaceId) onSelect;

  /// The viewer's role on the active side, when known.
  final String? roleLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final labels = l10n;
    final devActive = activeId == dev.id;
    final prodActive = activeId == prod.id;
    final active = devActive || prodActive;
    final theme = Theme.of(context);
    Widget environment(Workspace workspace, String label, String key, {required bool selected}) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: SizedBox(width: double.infinity, child: OutlinedButton(
        key: ValueKey(key),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 56), padding: AppSpacing.lgAll,
          backgroundColor: selected ? theme.colorScheme.secondaryContainer : null,
          foregroundColor: selected ? theme.colorScheme.onSecondaryContainer : null,
        ),
        onPressed: () => onSelect(workspace.id),
        child: Row(children: [
          Icon(selected ? Icons.check_circle : Icons.radio_button_unchecked,
              semanticLabel: selected ? (l10n.profilesActive) : null),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text(label)),
        ]),
      )),
    );
    if (theme.extension<MeTokens>() case final t?) {
      final hue = t.sourceHueOf(prod.id);
      return MeEntry(
        key: ValueKey('profile-pair-${dev.pairId}'),
        title: dev.name,
        hue: hue,
        open: active,
        face: faceOf(dev),
        lines: [
          if (roleLabel case final role?) Text(role),
          MeChips(
            children: [
              for (final (side, word, key, here) in [
                (prod, l10n.meRealBusiness, 'profile-pair-prod-${dev.pairId}', prodActive),
                (dev, l10n.meTestBusiness, 'profile-pair-dev-${dev.pairId}', devActive),
              ])
                MeSourceChip(
                  chipKey: ValueKey(key),
                  label: word,
                  selected: here,
                  onSelected: () => onSelect(side.id),
                ),
            ],
          ),
        ],
      );
    }
    final devLabel = l10n.environmentDev;
    final prodLabel = l10n.environmentProd;
    return Card(
      key: ValueKey('profile-pair-${dev.pairId}'),
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      color: active ? theme.colorScheme.surfaceContainer : null,
      child: ExpansionTile(
        initiallyExpanded: active,
        shape: const Border(), collapsedShape: const Border(),
        tilePadding: AppSpacing.lgAll, childrenPadding: AppSpacing.lgH,
        leading: WorkspaceAvatar(workspace: prodActive ? prod : dev),
        title: Text(dev.name, style: theme.textTheme.primaryValue?.strong),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (roleLabel != null) Text(roleLabel!, style: theme.textTheme.metadata),
          // The real side has no mark here, where its twin does not stand beside it.
          if (!prodActive) Text(devActive ? devLabel : labels.uxProfileChooseEnvironment),
        ]),
        children: [
          environment(dev, devLabel, 'profile-pair-dev-${dev.pairId}', selected: devActive),
          environment(prod, prodLabel, 'profile-pair-prod-${dev.pairId}', selected: prodActive),
        ],
      ),
    );
  }
}
