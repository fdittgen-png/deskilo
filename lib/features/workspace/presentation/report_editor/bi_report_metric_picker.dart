// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures a visual may be bound to: the registered modules this reader
// may read now, each with its unit, date basis and coverage, so the person
// sees what a figure is before choosing it. Nothing else can be bound: no
// formula, no field outside the registry.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/kit/choice_menu.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_modules.dart';
import '../../providers/workspace_providers.dart';
import '../widgets/bi_module_section.dart' show biModuleViews;
import 'bi_report_labels.dart';

/// The modules this reader may bind now, in registry order.
List<BiModule> biBindableModules(WidgetRef ref) => [
  for (final m in visibleBiModules(
    ref.read(enabledFeaturesSyncProvider),
    ref.read(myPermissionsProvider),
  ))
    if (biModuleViews.containsKey(m.id)) m,
];

/// "Percentage · reservation time · recorded history".
String biFigureFacts(AppLocalizations l10n, BiModule module) =>
    l10n.biEditorSourceNote(
      biUnitLabel(l10n, module.metric.unit),
      biDateBasisLabel(l10n, module.metric.dateBasis),
      biCoverageLabel(l10n, module.metric.coverage),
    );

/// Asks which of [modules] to bind; null when the person closes the list.
/// [context] is the control that asked: at the desk the figures open as a
/// menu under it, on a phone as a sheet (#4795 slice 7); the control names
/// the choice, each line says what its figure is.
Future<String?> pickBiMetric(BuildContext context, List<BiModule> modules) {
  final l10n = context.l10n;
  return showChoiceMenu<String>(context, sheetKey: const ValueKey('bi-metric-picker'), [
    for (final m in modules)
      MenuChoice<String>(
        key: ValueKey('bi-metric-${m.id}'),
        label: biModuleViews[m.id]!.title(l10n),
        subtitle: biFigureFacts(l10n, m),
        value: m.id,
      ),
  ]);
}
