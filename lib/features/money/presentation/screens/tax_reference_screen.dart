// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2477 -- the platform owner's editor of the tax reference store: values
// by domain and country with their validity, source and `confirmed` badge;
// a change is a new version (never an edit); every value has a history.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/kit/filter_chips.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../providers/tax_reference_providers.dart';
import '../widgets/tax_reference_history_sheet.dart';
import '../widgets/tax_reference_sheets.dart';

/// Opens the editor as a task: the platform owner's tools are reached from the profile list and need no route of
/// their own. #4795 slice 3 -- the side panel at the desk, a sheet on a phone.
Future<void> showTaxReferenceScreen(BuildContext context, {required bool canEdit}) =>
    showTask<void>(context, size: TaskSize.standard, builder: (_) => TaxReferenceScreen(canEdit: canEdit));

@visibleForTesting
class TaxReferenceScreen extends ConsumerStatefulWidget {
  const TaxReferenceScreen({super.key, this.canEdit = false});

  /// Whether the signed-in person is the platform owner (the server decides
  /// again): without it the screen shows nothing and offers nothing.
  final bool canEdit;

  @override
  ConsumerState<TaxReferenceScreen> createState() => _TaxReferenceScreenState();
}

class _TaxReferenceScreenState extends ConsumerState<TaxReferenceScreen> {
  TaxDomain _domain = TaxDomain.rate;
  String _today() => ref.read(clockProvider).now().toIso8601String().substring(0, 10);

  Future<bool> _openForm(TaxDomain domain, {TaxReferenceRow? from}) async {
    final saved = await showTaxReferenceVersionSheet(
      context,
      commands: ref.read(taxReferenceCommandsProvider),
      today: _today(),
      domain: domain,
      from: from,
      set: ref.read(taxReferenceSetProvider).value,
    );
    if (saved && mounted) ref.invalidate(taxReferenceSetProvider);
    return saved;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final owner = widget.canEdit;
    // #4795 slice 3 -- a Records page: the values of a domain in a table, the worded "Add a value" in the bar
    return MasterListPage(
      title: l10n.taxRefTitle,
      intro: owner ? l10n.taxRefIntro : null,
      create: owner
          ? ListNew(key: const ValueKey('tax-reference-add'), label: l10n.taxRefAdd, onPressed: () => _openForm(_domain))
          : null,
      table: !owner ? Center(child: Text(l10n.taxRefNotAllowed, textAlign: TextAlign.center)) : _body(context),
    );
  }

  Widget _body(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final async = ref.watch(taxReferenceSetProvider);
    final today = ref.watch(clockProvider).now().toIso8601String().substring(0, 10);
    return AsyncReadBody(
      value: async,
      onRetry: () => ref.invalidate(taxReferenceSetProvider),
      data: (set) {
        final rows = set.on(today).where(_domain).toList()
          ..sort((a, b) {
            final byCountry = a.country.compareTo(b.country);
            return byCountry != 0 ? byCountry : a.key.compareTo(b.key);
          });
        String id(TaxReferenceRow r) => '${r.domain.wire}-${r.country}-${r.key}';
        String value(TaxReferenceRow r) {
          final summary = taxValueSummary(l10n, r.value, format);
          return summary.isEmpty ? r.country : summary;
        }

        String confirmed(TaxReferenceRow r) => r.confirmed ? l10n.taxRefConfirmed : l10n.taxRefUnconfirmed;
        List<RecordAction<TaxReferenceRow>> actions(TaxReferenceRow r) => [
          RecordAction(
            id: 'history',
            label: l10n.taxRefHistory,
            icon: Icons.history,
            onRun: (r) => showTaxReferenceHistorySheet(
              context,
              set: set,
              row: r,
              commands: ref.read(taxReferenceCommandsProvider),
              today: today,
              onDone: () => ref.invalidate(taxReferenceSetProvider),
            ),
          ),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (set.origin == TaxReferenceOrigin.bundle) Text(l10n.taxRefOfflineCopy),
            const SizedBox(height: AppSpacing.sm),
            FilterChips<TaxDomain>(
              key: const ValueKey('tax-reference-domains'),
              options: [
                for (final d in TaxDomain.values)
                  (value: d, label: taxDomainLabel(context, d), key: ValueKey('tax-reference-domain-${d.wire}')),
              ],
              selected: _domain,
              onSelected: (d) => setState(() => _domain = d),
            ),
            Expanded(
              child: RecordsTable<TaxReferenceRow>(
                tableId: 'tax-reference',
                rows: rows,
                keyOf: id,
                nameOf: (r) => '${r.country} ${r.key}',
                searchText: (r) => '${r.country} ${r.key} ${value(r)} ${r.source}',
                onOpen: (r) => _openForm(r.domain, from: r),
                empty: EmptyState(
                  key: const ValueKey('tax-reference-empty'),
                  icon: Icons.rule_folder_outlined,
                  title: l10n.taxRefEmpty,
                ),
                columns: [
                  RecordColumn(
                    id: 'value',
                    label: l10n.biPrintColValue,
                    flex: 3,
                    hideable: false,
                    cell: (_, r) => Text(value(r), key: ValueKey('tax-reference-${id(r)}')),
                  ),
                  RecordColumn(id: 'country', label: l10n.workspaceCountryLabel, rank: 1, sortKey: (r) => r.country, cell: (_, r) => Text(r.country)),
                  RecordColumn(id: 'key', label: l10n.taxRefColumnKey, rank: 3, flex: 2, sortKey: (r) => r.key, sortsAsWritten: true, cell: (_, r) => Text(r.key)),
                  RecordColumn(
                    id: 'from',
                    label: l10n.taxRefValidFrom,
                    kind: RecordColumnKind.date,
                    rank: 2,
                    sortKey: (r) => r.validFrom,
                    cell: (_, r) => Text(format.isoDay(r.validFrom)),
                  ),
                  RecordColumn(id: 'source', label: l10n.taxRefSource, rank: 4, flex: 2, staysBeside: false, cell: (_, r) => Text(r.source)),
                  RecordColumn(id: 'state', label: l10n.masterListState, kind: RecordColumnKind.state, rank: 0, staysBeside: false, cell: (_, r) => Text(confirmed(r))),
                ],
                rowActions: actions,
                cardBuilder: (context, r) => RecordCard<TaxReferenceRow>(
                  key: ValueKey('tax-reference-${id(r)}'),
                  row: r,
                  title: value(r),
                  subtitle: '${r.country} · ${r.key} · ${l10n.taxRefValidFromDate(format.isoDay(r.validFrom))} · '
                      '${r.source} · ${confirmed(r)}',
                  actions: actions(r),
                  keyOf: (a) => ValueKey('tax-reference-${a.id}-${id(r)}'),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
