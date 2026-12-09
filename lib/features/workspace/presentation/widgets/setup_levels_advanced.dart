// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The advanced choices of the setup levels screen: the presets, a way back to the recommendation, a level per process,
// and (#3704, configuration C3) the additions beside the levels: each with its own switch and sentence, its state as the
// stored features say (on, off, or custom, which is kept as it is until the owner switches it), a suggestion, and what
// it needs first when a parent feature stays off.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../l10n/dictionary_labels.dart';
import '../../domain/setup_level_change.dart';
import '../../domain/setup_levels.dart';
import '../../domain/workspace_feature.dart';
import '../feature_names.dart';
import 'setup_process_choice.dart';

class SetupLevelsAdvanced extends StatelessWidget {
  const SetupLevelsAdvanced({
    super.key,
    required this.vector,
    required this.recommended,
    required this.busy,
    required this.chosenAny,
    required this.onPreset,
    required this.onLevel,
    required this.onSeeDemo,
    required this.additions,
    required this.requested,
    required this.suggested,
    required this.conflicts,
    required this.onAddition,
  });

  final SetupLevelVector vector;
  final Map<SetupProcess, SetupRecommendation> recommended;
  final bool busy;

  /// Whether the owner chose a level by hand: the way back to the recommendation shows.
  final bool chosenAny;

  /// A preset's levels, or null to go back to the recommendation.
  final ValueChanged<SetupLevelVector?> onPreset;
  final void Function(SetupProcess process, String level) onLevel;
  final Future<void> Function(String route) onSeeDemo;

  /// #3704 -- each addition as the stored features say.
  final Map<String, SetupAdditionState> additions;

  /// The additions the owner (or an answer) asks to switch, on or off.
  final Map<String, bool> requested;

  /// The additions the answers suggest, left off until switched.
  final Set<String> suggested;

  /// An addition whose parent feature stays off -> what it needs first.
  final Map<String, List<WorkspaceFeature>> conflicts;
  final void Function(String addition, {required bool on}) onAddition;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ExpansionTile(
      key: const ValueKey('setup-choices-advanced'),
      title: Text(l10n.setupChoicesAdvanced),
      children: [
        Text(l10n.setupLevelsPresets),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            for (final preset in SetupPreset.values)
              ActionChip(
                key: ValueKey('setup-preset-${preset.name}'),
                label: Text(l10n.setupPresetName(preset.name)),
                onPressed: busy ? null : () => onPreset(setupPresets[preset]),
              ),
          ],
        ),
        if (chosenAny) ...[
          Text(l10n.setupChoicesManual),
          TextButton(
            key: const ValueKey('setup-choices-reset'),
            onPressed: busy ? null : () => onPreset(null),
            child: Text(l10n.setupChoicesReset),
          ),
        ],
        for (final p in SetupProcess.values) ...[
          SetupProcessChoice(
            key: ValueKey('setup-process-${p.name}'),
            process: p,
            level: vector[p]!,
            reason: vector[p] == recommended[p]!.level
                ? l10n.setupReason(recommended[p]!.reason)
                : null,
            onChanged: (level) {
              if (!busy) onLevel(p, level);
            },
            onSeeDemo: (route) async {
              if (!busy) await onSeeDemo(route);
            },
          ),
          for (final a in setupAdditions)
            if (a.process == p) _addition(context, l10n, a),
        ],
      ],
    );
  }

  Widget _addition(
    BuildContext context,
    AppLocalizations l10n,
    SetupAddition a,
  ) {
    final state = additions[a.id] ?? SetupAdditionState.off;
    final on = requested[a.id] ?? state == SetupAdditionState.on;
    final conflict = conflicts[a.id];
    final note = conflict != null
        ? l10n.setupAdditionConflict(
            conflict.map((f) => featureName(l10n, f)).join(', '),
          )
        : !requested.containsKey(a.id) && state == SetupAdditionState.partial
        ? l10n.setupAdditionCustom
        : suggested.contains(a.id) && !on
        ? l10n.setupAdditionSuggested
        : null;
    return SwitchListTile(
      key: ValueKey('setup-addition-${a.id}'),
      contentPadding: const EdgeInsetsDirectional.only(start: AppSpacing.lg),
      title: Text(setupAdditionName(l10n, a.id)),
      subtitle: Text([setupAdditionSentence(l10n, a.id), ?note].join('\n')),
      value: on,
      onChanged: busy ? null : (v) => onAddition(a.id, on: v),
    );
  }
}

/// What an addition is called.
String setupAdditionName(AppLocalizations l10n, String id) => switch (id) {
  'door_tablet' => l10n.setupAdditionDoorTablet,
  'payment_reminders' => l10n.setupAdditionPaymentReminders,
  'carnets' => l10n.setupAdditionCarnets,
  'guest_passes' => l10n.setupAdditionGuestPasses,
  'report_design' => l10n.setupAdditionReportDesign,
  'stock' => l10n.setupAdditionStock,
  _ => l10n.setupAdditionUnsupported,
};

/// What an addition lets the business do.
String setupAdditionSentence(AppLocalizations l10n, String id) => switch (id) {
  'door_tablet' => l10n.setupAdditionDoorTabletDesc,
  'payment_reminders' => l10n.setupAdditionPaymentRemindersDesc,
  'carnets' => l10n.setupAdditionCarnetsDesc,
  'guest_passes' => l10n.setupAdditionGuestPassesDesc,
  'report_design' => l10n.setupAdditionReportDesignDesc,
  'stock' => l10n.setupAdditionStockDesc,
  _ => l10n.setupAdditionUnsupported,
};
