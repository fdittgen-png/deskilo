// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/amount_input.dart' show readAmountInput;
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../money/presentation/vat_price_label.dart';
import '../../../money/presentation/widgets/vat_rate_field.dart';
import '../../../money/providers/money_providers.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/accessory.dart';
import '../../providers/accessory_providers.dart';

/// Owner/admin accessory-catalog editor (#167, epic #163): name and
/// per-half-day supplement are configurable; accessories are deactivated,
/// never deleted (seat assignments and future bill lines reference them).
/// Mirrors the services catalog editor (#123).
///
/// #4795 slice 6 -- a Records page: the catalogue as a table at the desk and cards on a phone, "New accessory" in
/// the bar, and an accessory's editor on the kit's task surface (a sheet on a phone, the side panel at the desk).
class AccessoriesScreen extends ConsumerWidget {
  const AccessoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = ref.watch(accessoriesProvider(includeInactive: true));
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final currency = appFormatOf(context).moneyIn(workspace?.currencyCode);
    // #537/#542 — each row names the rate ITS supplement carries: the accessory's own rate, or the workspace default
    // when it has none.
    final chargesVat = workspace != null && vatRegimeFromWire(workspace.vatRegime) == VatRegime.vatRegistered;
    final vatRates = ref.watch(vatRatesProvider).value ?? const <VatRate>[]; // empty-ok: no rate named, the amount still shows

    String supplement(Accessory a) {
      if (a.supplementCents == 0) return l10n.accessoriesNoSupplement;
      final base = l10n.accessoriesPerHalfDay(currency.formatMinor(a.supplementCents));
      final rate = vatRateSuffix(
        chargesVat: chargesVat,
        rates: vatRates,
        vatRateId: a.vatRateId,
        format: appFormatOf(context),
      );
      return rate == null ? base : '$base · ${l10n.priceVatIncluded(rate)}';
    }

    return MasterListPage(
      title: l10n.accessoriesTitle,
      create: ListNew(
        key: const ValueKey('accessories-new'),
        label: l10n.accessoriesNew,
        onPressed: workspace == null ? null : () => _AccessoryEditor.open(context, workspace.id, null),
      ),
      table: RecordsTable<Accessory>(
        tableId: 'accessories',
        rows: read.recordRows,
        state: read.recordsState,
        error: read.error,
        onRetry: () => ref.invalidate(accessoriesProvider(includeInactive: true)),
        keyOf: (a) => a.id,
        searchText: (a) => a.name,
        onOpen: (a) => workspace == null ? null : _AccessoryEditor.open(context, workspace.id, a),
        empty: Text(l10n.accessoriesEmpty, key: const ValueKey('accessories-empty')),
        chips: [
          RecordChip(id: 'active', label: l10n.accessoriesActive, keeps: (a) => a.active),
          RecordChip(id: 'inactive', label: l10n.accessoriesInactive, keeps: (a) => !a.active),
        ],
        columns: [
          RecordColumn(
            id: 'name',
            label: l10n.accessoriesName,
            flex: 3,
            sortKey: (a) => a.name,
            cell: (context, a) => Text(a.name, key: ValueKey('accessories-row-${a.id}')),
          ),
          RecordColumn(
            id: 'supplement',
            label: l10n.accessoriesSupplement,
            kind: RecordColumnKind.number,
            rank: 1,
            flex: 3,
            sortKey: (a) => a.supplementCents,
            cell: (context, a) => Text(supplement(a)),
          ),
          RecordColumn(
            id: 'state',
            label: l10n.accessoriesActive,
            kind: RecordColumnKind.state,
            rank: 0,
            flex: 2,
            sortKey: (a) => a.active ? 0 : 1,
            cell: (context, a) => _state(l10n, a),
          ),
        ],
        cardBuilder: (context, a) => RecordCard<Accessory>(
          key: ValueKey('accessories-row-${a.id}'),
          row: a,
          title: a.name,
          subtitle: a.active ? supplement(a) : '${supplement(a)}\n${l10n.accessoriesInactive}',
        ),
      ),
    );
  }

  /// Whether an accessory is offered, in a word: an inactive one stays listed, never deleted.
  static Widget _state(AppLocalizations l10n, Accessory a) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: StatusChip(
      label: a.active ? l10n.accessoriesActive : l10n.accessoriesInactive,
      tone: a.active ? StatusTone.ok : StatusTone.neutral,
    ),
  );
}

/// The task of an accessory: its name, its supplement per half-day (gross), its VAT rate, and whether it is offered.
abstract final class _AccessoryEditor {
  static Future<void> open(BuildContext context, String workspaceId, Accessory? accessory) async {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    await showScopedFormSheet(context, (ref) {
      final workspace = ref.read(currentWorkspaceProvider).value;
      final currency = workspace?.currencyCode ?? format.currencyCode;
      final fields = FormControllers({
        'accessoryName': accessory?.name ?? '',
        'accessorySupplement': accessory == null
            ? ''
            : amountInputText(accessory.supplementCents, currency: currency, locale: format.locale),
      });
      var active = accessory?.active ?? true;
      var vatRateId = accessory?.vatRateId ?? '';
      AmountRead supplement() => readAmountInput(
        fields.text('accessorySupplement'),
        locale: format.locale,
        currency: currency,
        allowNegative: false,
      );
      return AppFormSheet(
        title: accessory == null ? l10n.accessoriesNew : l10n.accessoriesEdit,
        submitLabel: l10n.commonSave,
        submitKey: const ValueKey('accessories-save'),
        onDispose: fields.dispose,
        validate: () => {
          if (fields.text('accessoryName').trim().isEmpty) 'accessoryName': l10n.accessoriesNameRequired,
          if (supplement() case (minor: null, :final problem))
            'accessorySupplement': problem == null
                ? l10n.amountFieldRequired
                : amountInputProblemText(l10n, problem, currency: currency),
        },
        onSubmit: () async {
          try {
            await _save(ref, workspaceId, accessory, (
              name: fields.text('accessoryName').trim(),
              supplementCents: supplement().minor!,
              active: active,
              vatRateId: vatRateId,
            ));
          } on Object catch (e, st) {
            TraceLogger.instance.error('plan', 'accessory save failed', error: e, stackTrace: st);
            return l10n.workspaceGenericError;
          }
          ref.invalidate(accessoriesProvider);
          return null;
        },
        builder: (context, refresh) => [
          AppTextField(
            key: const ValueKey('accessories-name'),
            controller: fields['accessoryName'],
            fieldKey: 'accessoryName',
            label: l10n.accessoriesName,
            maxLength: TextLimits.accessoryName,
            autofocus: accessory == null,
          ),
          const FormGap(),
          AppAmountField(
            key: const ValueKey('accessories-supplement'),
            controller: fields['accessorySupplement'],
            fieldKey: 'accessorySupplement',
            label: l10n.accessoriesSupplement,
            // #537 — gross, like every DesKilo price.
            helper: priceVatHint(
              l10n,
              chargesVat: workspace != null && vatRegimeFromWire(workspace.vatRegime) == VatRegime.vatRegistered,
            ),
            currency: currency,
            allowNegative: false,
            isRequired: true,
          ),
          const FormGap(),
          // #542 — per-accessory rate, defaulted to the workspace default.
          VatRateField(
            key: const ValueKey('accessories-vat-rate-field'),
            rates: ref.read(vatRatesProvider).settled ?? const [], // empty-ok: the field offers the workspace default
            value: vatRateId,
            onChanged: (id) {
              vatRateId = id;
              refresh();
            },
          ),
          if (accessory != null)
            AppSwitchRow(
              key: const ValueKey('accessories-active'),
              title: l10n.accessoriesActive,
              value: active,
              onChanged: (v) {
                active = v;
                refresh();
              },
            ),
        ],
      );
    });
  }

  /// Creates [accessory] at the end of the catalogue's order, or changes it.
  static Future<void> _save(
    WidgetRef ref,
    String workspaceId,
    Accessory? accessory,
    ({String name, int supplementCents, bool active, String vatRateId}) draft,
  ) async {
    final repo = ref.read(accessoryRepositoryProvider);
    if (accessory != null) {
      await repo.updateAccessory(
        accessory.id,
        name: draft.name,
        supplementCents: draft.supplementCents,
        active: draft.active,
        vatRateId: draft.vatRateId,
      );
      return;
    }
    // New accessories append to the end of the catalog order, read fresh rather than from a list that may be unread.
    final existing = await ref.read(accessoriesProvider(includeInactive: true).future);
    final next = existing.fold<int>(-1, (max, a) => a.sortOrder > max ? a.sortOrder : max) + 1;
    await repo.createAccessory(
      workspaceId,
      name: draft.name,
      supplementCents: draft.supplementCents,
      sortOrder: next,
      vatRateId: draft.vatRateId,
    );
  }
}
