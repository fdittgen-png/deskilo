// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet of one kind of delivery charge: its code, its name, its VAT, whether it comes by itself, what it costs, and
// whether it is in use.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/amount_input.dart' show readAmountInput;
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/charge_code.dart';
import '../../providers/charge_code_providers.dart';
import '../../providers/money_providers.dart' show vatRatesProvider;
import '../standalone/line_rate_field.dart' show vatRateText;

/// Opens the sheet of [code] of the business [workspaceId], or of a new one (null). It saves through its own scope.
Future<void> showChargeCodeSheet(BuildContext context, {required String workspaceId, ChargeCode? code}) {
  final l10n = context.l10n;
  final form = _ChargeCodeForm(code, appFormatOf(context));
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: code == null ? l10n.chargeCodeNewTitle : code.label,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('charge-code-save'),
      onDispose: form.fields.dispose,
      validate: () => form.problems(l10n),
      refusedFields: () => form.refused(l10n),
      onSubmit: () async {
        final problem = await form.save(ref, workspaceId);
        // after a refusal too: somebody else's change is what the list shows next
        if (ref.context.mounted) ref.invalidate(chargeCodesProvider(workspaceId));
        return problem == null ? null : _problemText(l10n, problem);
      },
      builder: (context, refresh) => form.widgets(l10n, ref, refresh),
    ),
  );
}

/// The sentence of [problem].
String _problemText(AppLocalizations l10n, ChargeCodeProblem problem) => switch (problem) {
  ChargeCodeProblem.codeInvalid => l10n.chargeCodeCodeInvalid,
  ChargeCodeProblem.codeTaken => l10n.chargeCodeCodeTaken,
  ChargeCodeProblem.labelInvalid => l10n.chargeCodeNameInvalid,
  ChargeCodeProblem.rateMissing => l10n.chargeCodeRateMissing,
  ChargeCodeProblem.goesWithInvalid => l10n.chargeCodeWithInvalid,
  ChargeCodeProblem.amountInvalid || ChargeCodeProblem.freeFromInvalid => l10n.chargeCodeAmountInvalid,
  ChargeCodeProblem.stale => l10n.chargeCodeStale,
  ChargeCodeProblem.failed => l10n.chargeCodeNotSaved,
};

/// What the sheet holds until it is saved.
class _ChargeCodeForm {
  _ChargeCodeForm(this.existing, this.format)
    : ownRate = existing?.vatRateId != null,
      rateId = existing?.vatRateId,
      goesWith = existing?.goesWith ?? ChargeGoesWith.goods,
      auto = existing?.auto ?? false,
      active = existing?.active ?? true,
      fields = FormControllers({
        ChargeCodeFields.code: existing?.code ?? '',
        ChargeCodeFields.label: existing?.label ?? '',
        ChargeCodeFields.amount: _text(existing?.amountMinor, format),
        ChargeCodeFields.freeFrom: _text(existing?.freeFromMinor, format),
      });

  /// The code as it was read; null while a new one is made.
  final ChargeCode? existing;
  final AppFormat format;
  final FormControllers fields;
  bool ownRate, auto, active;
  String? rateId;

  /// What the charge is where it has a rate of its own.
  ChargeGoesWith goesWith;

  /// What the server refused last; null: nothing.
  ChargeCodeProblem? _refusal;

  /// One request per content, so that a save sent again after a lost answer makes no second code.
  final Map<String, String> _requests = {};

  static String _text(int? minor, AppFormat format) =>
      minor == null ? '' : amountInputText(minor, currency: format.currencyCode, locale: format.locale);

  /// The amount typed in [field].
  AmountRead _read(String field) => readAmountInput(
    fields.text(field),
    locale: format.locale,
    currency: format.currencyCode,
    allowNegative: false,
  );

  /// What is wrong with the fields, each under its own; the server judges the rest.
  FieldErrors problems(AppLocalizations l10n) {
    String? amount(String field, {required bool needed}) {
      final read = _read(field);
      if (read.problem case final problem?) return amountInputProblemText(l10n, problem, currency: format.currencyCode);
      return read.minor == 0 || (needed && read.minor == null) ? l10n.chargeCodeAmountInvalid : null;
    }

    final (code, label) = (fields.text(ChargeCodeFields.code).trim(), fields.text(ChargeCodeFields.label).trim());
    return {
      if (code.isEmpty || code.length > ChargeCodeLimits.code) ChargeCodeFields.code: l10n.chargeCodeCodeInvalid,
      if (label.isEmpty || label.length > ChargeCodeLimits.label) ChargeCodeFields.label: l10n.chargeCodeNameInvalid,
      if (ownRate && rateId == null) ChargeCodeFields.rate: l10n.chargeCodeRateMissing,
      ChargeCodeFields.amount: ?amount(ChargeCodeFields.amount, needed: auto),
      if (auto) ChargeCodeFields.freeFrom: ?amount(ChargeCodeFields.freeFrom, needed: false),
    };
  }

  /// The field the last refusal names, with its sentence; none when it is about the whole code.
  FieldErrors refused(AppLocalizations l10n) => switch (_refusal) {
    final problem? when problem.field != null => {problem.field!: _problemText(l10n, problem)},
    _ => const {},
  };

  /// Sends the code at the revision it was read; null when it was saved.
  Future<ChargeCodeProblem?> save(WidgetRef ref, String workspaceId) async {
    final code = ChargeCode(
      id: existing?.id,
      revision: existing?.revision,
      code: fields.text(ChargeCodeFields.code).trim(),
      label: fields.text(ChargeCodeFields.label).trim(),
      vatRateId: ownRate ? rateId : null,
      goesWith: goesWith,
      auto: auto,
      amountMinor: _read(ChargeCodeFields.amount).minor,
      // only a charge that comes by itself stays away from a free amount
      freeFromMinor: auto ? _read(ChargeCodeFields.freeFrom).minor : null,
      active: active,
    );
    final requestId = _requests.putIfAbsent('${code.toWire()}', newRequestId);
    return _refusal = await ref
        .read(chargeCodeCommandsProvider)
        .save(workspaceId, code, requestId: requestId);
  }

  /// The fields, in the order a person thinks of them.
  List<Widget> widgets(AppLocalizations l10n, WidgetRef ref, VoidCallback refresh) => [
    AppTextField(
      key: const ValueKey('charge-code-code'),
      controller: fields[ChargeCodeFields.code],
      fieldKey: ChargeCodeFields.code,
      label: l10n.chargeCodeCode,
      helper: l10n.chargeCodeCodeHint,
      maxLength: ChargeCodeLimits.code,
      // documents name the charge by it
      enabled: existing == null,
      autofocus: existing == null,
    ),
    const FormGap(),
    AppTextField(
      key: const ValueKey('charge-code-label'),
      controller: fields[ChargeCodeFields.label],
      fieldKey: ChargeCodeFields.label,
      label: l10n.chargeCodeName,
      maxLength: ChargeCodeLimits.label,
    ),
    const FormGap(),
    AppDropdownField<bool>(
      key: const ValueKey('charge-code-vat'),
      label: l10n.chargeCodeVat,
      value: ownRate,
      items: [(false, l10n.documentChargeVatFollows), (true, l10n.chargeCodeVatOwn)],
      itemKey: (own) => ValueKey(own ? 'charge-code-vat-own' : 'charge-code-vat-follow'),
      onChanged: (own) {
        ownRate = own ?? false;
        // one that follows the goods belongs to them, and starts so when it gets a rate of its own again
        if (!ownRate) goesWith = ChargeGoesWith.goods;
        refresh();
      },
    ),
    if (ownRate) ...[const FormGap(), _rateField(l10n, ref, refresh), const FormGap(), _goesWithField(l10n, refresh)],
    const FormGap(),
    AppSwitchRow(
      key: const ValueKey('charge-code-auto'),
      title: l10n.chargeCodeAuto,
      subtitle: l10n.chargeCodeAutoHint,
      value: auto,
      onChanged: (on) {
        auto = on;
        refresh();
      },
    ),
    const FormGap(),
    _amountField(ChargeCodeFields.amount, 'charge-code-amount', l10n.documentChargeAmount),
    if (auto) ...[
      const FormGap(),
      _amountField(ChargeCodeFields.freeFrom, 'charge-code-free-from', l10n.chargeCodeFreeFrom, l10n.chargeCodeFreeFromHint),
    ],
    if (existing != null) ...[
      const FormGap(),
      AppSwitchRow(
        key: const ValueKey('charge-code-active'),
        title: l10n.chargeCodeActive,
        subtitle: l10n.chargeCodeActiveHint,
        value: active,
        onChanged: (on) {
          active = on;
          refresh();
        },
      ),
    ],
  ];

  /// The rate of its own: the rates in use, and the one it has even where that was switched off since.
  Widget _rateField(AppLocalizations l10n, WidgetRef ref, VoidCallback refresh) {
    final rates = ref.watch(vatRatesProvider).settled ?? const <VatRate>[]; // empty-ok: a rate not read cannot be chosen, and the save asks for one
    return AppDropdownField<String>(
      key: const ValueKey('charge-code-rate'),
      fieldKey: ChargeCodeFields.rate,
      label: l10n.chargeCodeRate,
      value: rates.any((r) => r.id == rateId) ? rateId : null,
      items: [
        for (final rate in rates)
          if (rate.active || rate.id == existing?.vatRateId) (rate.id, vatRateText(format, rate)),
      ],
      itemKey: (id) => ValueKey('charge-code-rate-$id'),
      onChanged: (id) {
        rateId = id;
        refresh();
      },
    );
  }

  /// What the charge is for the VAT; the help says when it is a service of its own.
  Widget _goesWithField(AppLocalizations l10n, VoidCallback refresh) => AppDropdownField<ChargeGoesWith>(
    key: const ValueKey('charge-code-with'),
    fieldKey: ChargeCodeFields.goesWith,
    label: l10n.chargeCodeWith,
    helper: l10n.chargeCodeWithHint,
    value: goesWith,
    items: [(ChargeGoesWith.goods, l10n.chargeCodeWithGoods), (ChargeGoesWith.service, l10n.chargeCodeWithService)],
    itemKey: (it) => ValueKey('charge-code-with-${it.wire}'),
    onChanged: (it) {
      goesWith = it ?? ChargeGoesWith.goods;
      refresh();
    },
  );

  /// The amount held under [field], in the business's currency.
  Widget _amountField(String field, String key, String label, [String? helper]) => AppAmountField(
    key: ValueKey(key),
    controller: fields[field],
    fieldKey: field,
    label: label,
    helper: helper,
    currency: format.currencyCode,
    allowNegative: false,
  );
}
