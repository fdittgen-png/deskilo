// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4442 -- Settings > Units of measure: the units the business's items, quotes and invoices are measured in, grouped by what they
// measure, each with its conversion line (1 km = 1000 m). The owner and the admins add a unit, rename one, set its UN/ECE code
// and archive one nobody uses; the built-in units are always there and their factors never change. The server decides what is
// refused and the screen says it in words; nothing is changed on a failed read. While the function is switched off the page
// stays open, because quotes and invoices still name these units: it only shows them and says where the switch is.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/master_list_page.dart';
import '../../../core/ui/kit/records_table.dart';
import '../../../core/ui/loading_view.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/presentation/widgets/switched_off_notice.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/measure_unit_form.dart';
import '../domain/stock_config.dart';
import '../domain/workspace_units.dart';
import '../providers/workspace_units_providers.dart';
import 'measure_unit_sheet.dart';
import 'measure_unit_text.dart';
import 'stock_config_text.dart';
import 'unit_conversions_section.dart';

/// The business's units of measure and what converts to what: changed here while the function is on, only read while it is
/// off.
class UnitsOfMeasureScreen extends ConsumerWidget {
  const UnitsOfMeasureScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final on = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.unitsOfMeasure);
    final read = workspaceId == null ? null : ref.watch(workspaceUnitListProvider(workspaceId));
    // #4795 slice 3 -- a Records page: the units in a table grouped by what they measure, "New unit" worded in the bar (once
    // the units are read: a new one is checked against them), what converts to what below
    return MasterListPage(
      title: l10n.featureUnitsOfMeasureTitle,
      intro: on ? l10n.measureUnitsIntro : l10n.measureUnitsIntroBuiltIn,
      create: on
          ? ListNew(
              key: const ValueKey('measure-units-new'),
              label: l10n.measureUnitNew,
              onPressed: switch ((workspaceId, read?.value)) {
                (final id?, final all?) => () => _edit(context, ref, id, all, null),
                _ => null,
              },
            )
          : null,
      actions: [HelpDot(l10n.featureUnitsOfMeasureTitle, anchor: HelpAnchor.settingsUnits)],
      table: switch ((workspaceId, read)) {
        (final id?, final units?) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!on) ...[const SwitchedOffNotice(feature: WorkspaceFeature.unitsOfMeasure), const FormGap()],
            Expanded(
              flex: 3,
              child: _Units(
                read: units,
                onRetry: () => ref.invalidate(workspaceUnitListProvider(id)),
                onEdit: on ? (u) => _edit(context, ref, id, units.value ?? const [], u) : null, // empty-ok: a row is read
                onArchive: on ? (u) => _archive(context, ref, id, u) : null,
              ),
            ),
            // #4479 -- what converts to what is defined, never implied
            if (units.value case final all?)
              Flexible(
                child: SingleChildScrollView(child: UnitConversionsSection(workspaceId: id, units: all, readOnly: !on)),
              ),
          ],
        ),
        _ => const LoadingView(),
      },
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, String workspaceId, List<WorkspaceUnit> all, WorkspaceUnit? unit) =>
      showMeasureUnitSheet(
        context,
        ref.read(workspaceUnitsProvider),
        workspaceId: workspaceId,
        all: all,
        unit: unit,
        onDone: () async => ref.invalidate(workspaceUnitListProvider(workspaceId)),
      );

  Future<void> _archive(BuildContext context, WidgetRef ref, String workspaceId, WorkspaceUnit unit) async {
    final l10n = context.l10n;
    try {
      await ref.read(workspaceUnitsProvider).archive(workspaceId, requestId: newRequestId(), code: unit.code, archived: !unit.archived);
      ref.invalidate(workspaceUnitListProvider(workspaceId));
    } on StockConfigRefused catch (e, stack) {
      TraceLogger.instance.warn('stock', 'archiving a unit was refused: ${e.reason}', error: e, stackTrace: stack);
      if (context.mounted) AppSnack.error(context, stockRefusalText(l10n, e.reason, subject: StockSubject.archivedUnit));
    }
  }
}

/// The units as a records table, grouped by what they measure: the name, what it measures, its conversion
/// line and whether it is built in or archived. A row opens the unit; a unit of the business's own is archived or
/// shown again from its row. Without [onEdit] and [onArchive] the units are only read.
class _Units extends StatelessWidget {
  const _Units({required this.read, required this.onRetry, required this.onEdit, required this.onArchive});

  final AsyncValue<List<WorkspaceUnit>> read;
  final VoidCallback onRetry;
  final void Function(WorkspaceUnit unit)? onEdit;
  final void Function(WorkspaceUnit unit)? onArchive;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final units = read.recordRows;
    // grouped by what they measure, in the order of the dimensions, each group as it was read
    final rows = [
      for (final d in UnitDimension.values) ...units.where((u) => u.dimension == d),
    ];
    // #5061 -- the base unit converts to nothing but itself ("1 m2 = 1 m²" said nothing): its line is left empty
    String line(WorkspaceUnit u) {
      final base = baseUnitOf(units, u.dimension);
      if (base != null && base.code == u.code) return '';
      return l10n.measureUnitLine(u.code, appFormatOf(context).quantityText(factorText(u)), base == null ? '' : measureUnitName(l10n, base));
    }

    String tags(WorkspaceUnit u) =>
        [if (u.builtIn) l10n.measureUnitBuiltIn, if (u.archived) l10n.measureUnitArchivedTag].join(' · ');
    List<RecordAction<WorkspaceUnit>> actions(WorkspaceUnit u) => [
      if (onArchive case final archive? when !u.builtIn)
        RecordAction(
          id: 'archive',
          label: u.archived ? l10n.measureUnitRestore : l10n.measureUnitArchive,
          icon: u.archived ? Icons.unarchive_outlined : Icons.archive_outlined,
          onRun: archive,
        ),
    ];
    return RecordsTable<WorkspaceUnit>(
      tableId: 'measure-units',
      rows: rows,
      state: read.recordsState,
      error: read.error,
      onRetry: onRetry,
      keyOf: (u) => u.code,
      nameOf: (u) => measureUnitName(l10n, u),
      searchText: (u) => '${u.code} ${measureUnitName(l10n, u)} ${measureDimensionText(l10n, u.dimension)}',
      onOpen: onEdit ?? (_) {},
      empty: const SizedBox.shrink(),
      columns: [
        RecordColumn(
          id: 'name',
          label: l10n.measureUnitNameField,
          flex: 3,
          hideable: false,
          sortKey: (u) => measureUnitName(l10n, u),
          cell: (_, u) => Text(measureUnitName(l10n, u), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'dimension',
          label: l10n.measureUnitDimensionField,
          flex: 2,
          sortKey: (u) => u.dimension.index,
          cell: (_, u) => Text(measureDimensionText(l10n, u.dimension)),
        ),
        RecordColumn(id: 'line', label: l10n.measureUnitFactorField, flex: 3, cell: (_, u) => Text(line(u))),
        RecordColumn(id: 'state', label: l10n.masterListState, flex: 2, staysBeside: false, cell: (_, u) => Text(tags(u))),
      ],
      rowActions: onArchive == null ? null : actions,
      cardBuilder: (context, u) => RecordCard<WorkspaceUnit>(
        key: ValueKey('measure-unit-${u.code}'),
        row: u,
        title: measureUnitName(l10n, u),
        subtitle: [measureDimensionText(l10n, u.dimension), if (line(u).isNotEmpty) line(u), if (tags(u).isNotEmpty) tags(u)].join(' · '),
        actions: actions(u),
        keyOf: (a) => ValueKey('measure-unit-${a.id}-${u.code}'),
      ),
    );
  }
}
