// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/workspace_currency.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/carnets.dart';
import '../../domain/credit_product.dart';
import '../../providers/credit_providers.dart';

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
  final _name = TextEditingController();
  final _halfDays = TextEditingController();
  final _price = TextEditingController();
  final _validity = TextEditingController();

  /// #4650 -- what is wrong, by field (`name`, `halfDays`, `price`, `validity`), and whether a carnet is being added.
  Map<String, String> _errors = const {};
  bool _busy = false;
  bool _showOff = false;

  @override
  void dispose() {
    _name.dispose();
    _halfDays.dispose();
    _price.dispose();
    _validity.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (_busy) return;
    final l10n = context.l10n;
    final name = _name.text.trim();
    final halfDays = int.tryParse(_halfDays.text.trim());
    final price = appFormatOf(context).parseMinor(_price.text);
    final validityRaw = _validity.text.trim();
    final validity = validityRaw.isEmpty ? null : int.tryParse(validityRaw);
    // #4650 -- each field that does not hold is said under it; one press adds one carnet
    final errors = {
      if (name.isEmpty) _F.name: l10n.sessionNameRequired,
      if (halfDays == null || halfDays < 1 || halfDays > 500) _F.halfDays: l10n.carnetHalfDaysRange,
      if (price == null) _F.price: l10n.fieldProblemNotANumber,
      if (validityRaw.isNotEmpty && validity == null) _F.validity: l10n.carnetValidityInvalid,
    };
    setState(() {
      _errors = errors;
      _busy = errors.isEmpty;
    });
    if (errors.isNotEmpty || halfDays == null || price == null) return;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'carnet create failed',
      errorText: l10n.carnetNotSaved,
      action: () => addCarnet(ref,
          name: name,
          halfDays: halfDays,
          priceCents: price,
          validityMonths: validity),
    );
    if (mounted) setState(() => _busy = false);
    if (ok && mounted) AppSnack.success(context, l10n.billingSaved);
    if (ok) {
      _name.clear();
      _halfDays.clear();
      _price.clear();
      _validity.clear();
    }
  }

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
    final money = appFormatOf(context).moneyIn(WorkspaceCurrency.code);
    return Column(
      key: const ValueKey('carnets-editor'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.carnetsTitle,
            style: Theme.of(context).textTheme.titleMedium),
        if (products.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Text(l10n.carnetsEmpty),
          ),
        // #4650 -- the switched-off carnets only when asked for
        for (final p in products)
          if (p.active || _showOff)
          SwitchListTile(
            key: ValueKey('carnet-${p.id}'),
            contentPadding: EdgeInsets.zero,
            // #4650 -- the carnet corrected in its sheet; a sale keeps what it was sold with
            secondary: IconButton(
              key: ValueKey('carnet-edit-${p.id}'),
              icon: const Icon(Icons.edit_outlined),
              tooltip: l10n.carnetEdit,
              onPressed: () => _showCarnetEditSheet(
                context,
                p,
                save: ({required name, required halfDays, required priceCents, validityMonths}) async {
                  await ref.read(creditRepositoryProvider).updateCreditProduct(
                    p.id,
                    name: name,
                    halfDays: halfDays,
                    priceCents: priceCents,
                    validityMonths: validityMonths,
                  );
                  ref.invalidate(creditProductsProvider);
                },
              ),
            ),
            title: Text(p.name),
            subtitle:
                Text(l10n.carnetSummary(p.halfDays, money.formatMinor(p.priceCents))),
            value: p.active,
            onChanged: (on) => runGuarded(
              context,
              domain: 'money',
              message: 'carnet toggle failed',
              errorText: l10n.carnetNotSaved,
              action: () => setCarnetActive(ref, p.id, active: on),
            ),
          ),
        if (products.any((p) => !p.active))
          SwitchListTile(
            key: const ValueKey('carnets-show-off'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.billingShowSwitchedOff),
            value: _showOff,
            onChanged: (v) => setState(() => _showOff = v),
          ),
        AppTextField(
          key: const ValueKey('carnet-name'),
          controller: _name,
          label: l10n.carnetName,
          error: _errors[_F.name],
        ),
        Row(children: [
          Expanded(
            child: AppTextField(
              key: const ValueKey('carnet-half-days'),
              controller: _halfDays,
              keyboardType: TextInputType.number,
              label: l10n.carnetHalfDays,
              error: _errors[_F.halfDays],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: AppTextField(
              key: const ValueKey('carnet-price'),
              controller: _price,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              label: l10n.servicesPrice,
              suffixText: money.currencySymbol,
              error: _errors[_F.price],
            ),
          ),
        ]),
        AppTextField(
          key: const ValueKey('carnet-validity'),
          controller: _validity,
          keyboardType: TextInputType.number,
          label: l10n.carnetValidity,
          error: _errors[_F.validity],
        ),
        const SizedBox(height: AppSpacing.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            key: const ValueKey('carnet-add'),
            onPressed: _busy ? null : _add,
            icon: const Icon(Icons.add),
            label: Text(l10n.carnetAdd),
          ),
        ),
      ],
    );
  }
}

/// #4650 -- corrects [product]: its name, half-days, price and validity. A carnet already sold keeps the half-days and
/// the price it was sold with (the sale wrote them on the member's credit).
Future<void> _showCarnetEditSheet(
  BuildContext context,
  CreditProduct product, {
  required Future<void> Function({required String name, required int halfDays, required int priceCents, int? validityMonths})
  save,
}) async {
  final l10n = context.l10n;
  final format = appFormatOf(context);
  final fields = FormControllers({
    _F.name: product.name,
    _F.halfDays: '${product.halfDays}',
    _F.price: amountInputText(product.priceCents, currency: WorkspaceCurrency.code, locale: format.locale),
    _F.validity: product.validityMonths?.toString() ?? '',
  });
  final saved = await showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.carnetEdit,
      submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
      submitKey: const ValueKey('carnet-edit-save'),
      onDispose: fields.dispose,
      validate: () {
        final halfDays = int.tryParse(fields.text(_F.halfDays).trim());
        final validity = fields.text(_F.validity).trim();
        return {
          if (fields.text(_F.name).trim().isEmpty) _F.name: l10n.sessionNameRequired,
          if (halfDays == null || halfDays < 1 || halfDays > 500) _F.halfDays: l10n.carnetHalfDaysRange,
          if (format.parseMinor(fields.text(_F.price)) == null) _F.price: l10n.fieldProblemNotANumber,
          if (validity.isNotEmpty && int.tryParse(validity) == null) _F.validity: l10n.carnetValidityInvalid,
        };
      },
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
          TraceLogger.instance.warn('money', 'a carnet was not corrected', error: e, stackTrace: st);
          return l10n.carnetNotSaved;
        }
      },
      builder: (context, refresh) => [
        Text(l10n.carnetEditNote, style: Theme.of(context).textTheme.bodySmall),
        const FormGap(),
        AppTextField(
          key: const ValueKey('carnet-edit-name'),
          controller: fields[_F.name],
          fieldKey: _F.name,
          label: l10n.carnetName,
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('carnet-edit-half-days'),
          controller: fields[_F.halfDays],
          fieldKey: _F.halfDays,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          label: l10n.carnetHalfDays,
        ),
        const FormGap(),
        AppAmountField(
          key: const ValueKey('carnet-edit-price'),
          controller: fields[_F.price],
          fieldKey: _F.price,
          label: l10n.servicesPrice,
          currency: WorkspaceCurrency.code,
          allowNegative: false,
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('carnet-edit-validity'),
          controller: fields[_F.validity],
          fieldKey: _F.validity,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          label: l10n.carnetValidity,
        ),
      ],
    ),
  );
  if (saved && context.mounted) AppSnack.success(context, l10n.billingSaved);
}
