// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/workspace_currency.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/records_in_section.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/carnets.dart';
import '../../domain/credit_product.dart';
import '../../providers/credit_providers.dart';
import '../vat_price_label.dart';

/// #1279 — the carnet catalogue in Billing: what the workspace sells, each
/// with its switch, and a form to add one. A carnet already sold is
/// switched off rather than edited, like a day package: the price a member
/// paid stays the price of what they bought.
/// #4650 -- the fields of a new carnet, by the key a problem is filed under.
abstract final class _F {
  static const name = 'name';
  static const halfDays = 'halfDays';
  static const price = 'price';
  static const validity = 'validity';
}

class CarnetsEditor extends ConsumerStatefulWidget {
  const CarnetsEditor({super.key});

  @override
  ConsumerState<CarnetsEditor> createState() => _CarnetsEditorState();
}

class _CarnetsEditorState extends ConsumerState<CarnetsEditor> {
  /// #4650 -- whether the switched-off carnets show.
  bool _showOff = false;

  /// Whether the business charges VAT: only then does the price field speak of it.
  bool get _chargesVat => chargesVatOf(ref.read(currentWorkspaceProvider).value?.vatRegime ?? '');

  Future<void> _edit(CreditProduct p) => _showCarnetSheet(
    context,
    p,
    chargesVat: _chargesVat,
    save: ({required name, required halfDays, required priceCents, validityMonths}) => ref
        .read(carnetCorrectionProvider)
        .call(p.id, name: name, halfDays: halfDays, priceCents: priceCents, validityMonths: validityMonths),
  );

  Future<void> _add() => _showCarnetSheet(
    context,
    null,
    chargesVat: _chargesVat,
    save: ({required name, required halfDays, required priceCents, validityMonths}) =>
        addCarnet(ref, name: name, halfDays: halfDays, priceCents: priceCents, validityMonths: validityMonths),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final productsRead = ref.watch(creditProductsProvider);
    // #3680 — the choices are offered only from a list that was read.
    final standIn = ReadsAnswer.of([productsRead]).standIn(
      onRetry: () => ref.invalidate(creditProductsProvider),
    );
    if (standIn != null) return standIn;
    final products = productsRead.requireValue;
    final shown = [
      for (final p in products)
        if (p.active || _showOff) p,
    ];
    final money = appFormatOf(context).moneyIn(WorkspaceCurrency.code);
    String validity(CreditProduct p) => p.validityMonths == null ? '' : l10n.carnetValidMonths(p.validityMonths!);
    // a carnet's switch writes at once (#4646)
    Widget onOff(CreditProduct p) => Semantics(
      label: p.name,
      child: Switch(
        key: ValueKey('carnet-${p.id}'),
        value: p.active,
        onChanged: (on) => runGuarded(
          context,
          domain: 'money',
          message: 'carnet toggle failed',
          errorText: l10n.carnetNotSaved,
          action: () => setCarnetActive(ref, p.id, active: on),
        ),
      ),
    );
    return Column(
      key: const ValueKey('carnets-editor'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // #4644 -- the carnets' name stands beside this card (the billing page's sections)
        // #4646 -- a carnet's switch writes at once, beside the billing page's Save
        Text(l10n.billingSwitchesApplyAtOnce, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: AppSpacing.sm),
        // #4689 -- the carnets as a table; one corrected or added in a task beside it
        RecordsInSection(
          rows: shown.length,
          table: RecordsTable<CreditProduct>(
            tableId: 'billing-carnets',
            rows: shown,
            keyOf: (p) => p.id,
            searchText: (p) => p.name,
            onOpen: _edit,
            empty: Text(l10n.carnetsEmpty),
            cardBuilder: (context, p) => ListTile(
              key: ValueKey('carnet-row-${p.id}'),
              contentPadding: EdgeInsets.zero,
              onTap: () => _edit(p),
              title: Text(p.name),
              subtitle: Text(
                [l10n.carnetSummary(p.halfDays, money.formatMinor(p.priceCents)), validity(p)]
                    .where((t) => t.isNotEmpty)
                    .join(' · '),
              ),
              trailing: onOff(p),
            ),
            columns: [
              RecordColumn(
                id: 'name',
                label: l10n.carnetName,
                flex: 4,
                hideable: false,
                sortKey: (p) => p.name.toLowerCase(),
                cell: (_, p) => Text(p.name, key: ValueKey('carnet-row-${p.id}'), overflow: TextOverflow.ellipsis),
              ),
              RecordColumn(
                id: 'halfDays',
                label: l10n.carnetHalfDays,
                flex: 2,
                numeric: true,
                sortKey: (p) => p.halfDays,
                cell: (_, p) => Text('${p.halfDays}'),
              ),
              RecordColumn(
                id: 'price',
                label: l10n.servicesPrice,
                flex: 3,
                numeric: true,
                sortKey: (p) => p.priceCents,
                cell: (_, p) => Text(money.formatMinor(p.priceCents)),
              ),
              RecordColumn(id: 'validity', label: l10n.carnetValidityColumn, flex: 3, cell: (_, p) => Text(validity(p))),
              RecordColumn(id: 'on', label: l10n.billingOnColumn, flex: 2, hideable: false, cell: (_, p) => onOff(p)),
            ],
          ),
        ),
        // #4650 -- the switched-off carnets only when asked for
        if (products.any((p) => !p.active))
          SwitchListTile(
            key: const ValueKey('carnets-show-off'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.billingShowSwitchedOff),
            value: _showOff,
            onChanged: (v) => setState(() => _showOff = v),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.tonalIcon(
            key: const ValueKey('carnet-new'),
            onPressed: _add,
            icon: const Icon(Icons.add),
            label: Text(l10n.carnetAdd),
          ),
        ),
      ],
    );
  }
}

/// #4650 -- corrects [product]: its name, half-days, price and validity. A carnet already sold keeps the half-days and
/// the price it was sold with (the sale wrote them on the member's credit). #4689 -- with no [product], a new carnet;
/// a task beside the carnets' table at the desk.
Future<void> _showCarnetSheet(
  BuildContext context,
  CreditProduct? product, {
  required bool chargesVat,
  required Future<void> Function({required String name, required int halfDays, required int priceCents, int? validityMonths})
  save,
}) async {
  final l10n = context.l10n;
  final format = appFormatOf(context);
  final fields = FormControllers(_carnetStart(product, format));
  // #4689 -- a new carnet or a correction: its words and the keys of its fields
  final (title, submit, keys) = product == null
      ? (l10n.carnetAdd, l10n.carnetAdd, _addKeys)
      : (l10n.carnetEdit, MaterialLocalizations.of(context).saveButtonLabel, _editKeys);
  final saved = await showTask<bool>(
    context,
    size: TaskSize.standard,
    builder: (_) => AppFormSheet(
      title: title,
      submitLabel: submit,
      submitKey: ValueKey(keys.submit),
      onDispose: fields.dispose,
      validate: () => _carnetProblems(fields, l10n, format),
      onSubmit: () async {
        try {
          final validity = fields.text(_F.validity).trim();
          await save(
            name: fields.text(_F.name).trim(),
            halfDays: int.parse(fields.text(_F.halfDays).trim()),
            priceCents: format.parseMinor(fields.text(_F.price))!,
            validityMonths: validity.isEmpty ? null : int.parse(validity),
          );
          return null;
        } on Object catch (e, st) {
          TraceLogger.instance.warn('money', 'a carnet was not saved', error: e, stackTrace: st);
          return l10n.carnetNotSaved;
        }
      },
      builder: (context, refresh) => [
        if (product != null) ...[
          Text(l10n.carnetEditNote, style: Theme.of(context).textTheme.bodySmall),
          const FormGap(),
        ],
        AppTextField(
          key: ValueKey(keys.name),
          controller: fields[_F.name],
          fieldKey: _F.name,
          label: l10n.carnetName,
        ),
        const FormGap(),
        AppTextField(
          key: ValueKey(keys.halfDays),
          controller: fields[_F.halfDays],
          fieldKey: _F.halfDays,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          label: l10n.carnetHalfDays,
        ),
        const FormGap(),
        AppAmountField(
          key: ValueKey(keys.price),
          controller: fields[_F.price],
          fieldKey: _F.price,
          label: chargesVat ? l10n.sessionProductPriceVatAny : l10n.servicesPrice,
          currency: WorkspaceCurrency.code,
          allowNegative: false,
        ),
        const FormGap(),
        AppTextField(
          key: ValueKey(keys.validity),
          controller: fields[_F.validity],
          fieldKey: _F.validity,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          label: l10n.carnetValidity,
        ),
      ],
    ),
  );
  if ((saved ?? false) && context.mounted) AppSnack.success(context, l10n.billingSaved);
}

/// #4689 -- what a carnet's fields start with: empty for a new one, its own values for a correction.
Map<String, String> _carnetStart(CreditProduct? product, AppFormat format) => product == null
    ? const {_F.name: '', _F.halfDays: '', _F.price: '', _F.validity: ''}
    : {
        _F.name: product.name,
        _F.halfDays: '${product.halfDays}',
        _F.price: amountInputText(product.priceCents, currency: WorkspaceCurrency.code, locale: format.locale),
        _F.validity: product.validityMonths?.toString() ?? '',
      };

/// #4650 -- what is wrong with a carnet's fields, by field.
Map<String, String> _carnetProblems(FormControllers fields, AppLocalizations l10n, AppFormat format) {
  final halfDays = int.tryParse(fields.text(_F.halfDays).trim());
  final validity = fields.text(_F.validity).trim();
  return {
    if (fields.text(_F.name).trim().isEmpty) _F.name: l10n.sessionNameRequired,
    if (halfDays == null || halfDays < 1 || halfDays > 500) _F.halfDays: l10n.carnetHalfDaysRange,
    if (format.parseMinor(fields.text(_F.price)) == null) _F.price: l10n.fieldProblemNotANumber,
    if (validity.isNotEmpty && int.tryParse(validity) == null) _F.validity: l10n.carnetValidityInvalid,
  };
}

/// #4689 -- the keys of a carnet task's fields, new or corrected, named whole for the task recorder.
typedef _CarnetKeys = ({String submit, String name, String halfDays, String price, String validity});
const _CarnetKeys _addKeys = (
  submit: 'carnet-add',
  name: 'carnet-name',
  halfDays: 'carnet-half-days',
  price: 'carnet-price',
  validity: 'carnet-validity',
);
const _CarnetKeys _editKeys = (
  submit: 'carnet-edit-save',
  name: 'carnet-edit-name',
  halfDays: 'carnet-edit-half-days',
  price: 'carnet-edit-price',
  validity: 'carnet-edit-validity',
);
