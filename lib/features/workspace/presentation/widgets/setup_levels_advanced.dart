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

  /// A quick start, or null to go back to the recommendation.
  final ValueChanged<SetupPreset?> onPreset;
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
                onPressed: busy ? null : () => onPreset(preset),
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
      title: Text(_name(l10n, a.id)),
      subtitle: Text([_sentence(l10n, a.id), ?note].join('\n')),
      value: on,
      onChanged: busy ? null : (v) => onAddition(a.id, on: v),
    );
  }
}

/// What each addition is called and what it lets the business do; an id this app does not know reads as unsupported.
final Map<String, (String Function(AppLocalizations) name, String Function(AppLocalizations) sentence)> _words = {
  'door_tablet': ((l) => l.setupAdditionDoorTablet, (l) => l.setupAdditionDoorTabletDesc),
  'payment_reminders': ((l) => l.setupAdditionPaymentReminders, (l) => l.setupAdditionPaymentRemindersDesc),
  'carnets': ((l) => l.setupAdditionCarnets, (l) => l.setupAdditionCarnetsDesc),
  'guest_passes': ((l) => l.setupAdditionGuestPasses, (l) => l.setupAdditionGuestPassesDesc),
  'report_design': ((l) => l.setupAdditionReportDesign, (l) => l.setupAdditionReportDesignDesc),
  'stock': ((l) => l.setupAdditionStock, (l) => l.setupAdditionStockDesc),
  'sessions': ((l) => l.featureSessionsTitle, (l) => l.setupAdditionSessionsDesc),
  'teachers': ((l) => l.setupAdditionTeachers, (l) => l.setupAdditionTeachersDesc),
  'member_invoices': ((l) => l.setupAdditionMemberInvoices, (l) => l.setupAdditionMemberInvoicesDesc),
  'quotes': ((l) => l.setupAdditionQuotes, (l) => l.setupAdditionQuotesDesc),
  'orders': ((l) => l.setupAdditionOrders, (l) => l.setupAdditionOrdersDesc),
  'projects': ((l) => l.setupAdditionProjects, (l) => l.setupAdditionProjectsDesc),
  'till': ((l) => l.setupAdditionTill, (l) => l.setupAdditionTillDesc),
  'premises': ((l) => l.setupAdditionPremises, (l) => l.setupAdditionPremisesDesc),
  'sites': ((l) => l.setupAdditionSites, (l) => l.setupAdditionSitesDesc),
  'client_records': ((l) => l.featureClientRecordsTitle, (l) => l.setupAdditionClientRecordsDesc),
  'staff': ((l) => l.setupAdditionStaff, (l) => l.setupAdditionStaffDesc),
};

String _name(AppLocalizations l10n, String id) => _words[id]?.$1(l10n) ?? l10n.setupAdditionUnsupported;

String _sentence(AppLocalizations l10n, String id) => _words[id]?.$2(l10n) ?? l10n.setupAdditionUnsupported;
