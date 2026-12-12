// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/cents.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../events/providers/event_providers.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/submit_expense.dart';
import '../../domain/service_item.dart';
import '../../providers/expense_category_providers.dart';
import '../../providers/money_providers.dart';
import '../expense_category_names.dart';
import 'expense_outcome_text.dart';
import 'expense_vat_fields.dart';

Future<void> showExpenseSheet(
  BuildContext context,
  WidgetRef ref,
  MoneyFormat currency,
) async {
  final l10n = context.l10n;
  final workspace = ref.read(currentWorkspaceProvider).value;
  if (workspace == null) return;

  // #4512 -- the business's own categories: whenExpenseVatRead read them, and opened the sheet only with one on offer
  final categories = activeExpenseCategories(await ref.read(expenseCategoriesProvider(workspace.id).future));

  // The form's text, created on demand and disposed with the sheet.
  final fields = FormControllers({'supplyQuantity': '1', 'deductible': '100'});
  var category = categories.first.code;
  // #731 — a supply for the space: name (or an existing item), how
  // many, what a consumption will cost.
  final suppliesOn = ref
      .read(enabledFeaturesSyncProvider)
      .contains(WorkspaceFeature.supplyExpenses);
  final existing = suppliesOn
      ? await ref.read(servicesProvider.future)
      : const <ServiceItem>[];
  var isSupply = false;
  ServiceItem? supplyItem;
  // #2357 — input VAT: the rate the expense carries, the share the space
  // may deduct and whether it bought a fixed asset.
  final vatRates = await expenseVatRates(ref, workspace.vatRegime);
  if (!context.mounted) return;
  final format = appFormatOf(context); // #4943 -- read when the sheet opens, not through the page later
  final vat = ExpenseVatChoice.of(ref, workspace.countryCode, fields, keyPrefix: 'expense');
  void prefillUnit() {
    final cents = format.parseMinor(fields['amount'].text) ?? 0;
    final qty = int.tryParse(fields['supplyQuantity'].text) ?? 0;
    if (cents > 0 && qty > 0) {
      fields['supplyUnit'].text = centsToMajor((cents + qty - 1) ~/ qty); // #1140
    }
  }

  ExpenseDraft draft() => ExpenseDraft(locale: format.locale,
    amount: fields['amount'].text,
    category: category,
    description: fields['description'].text,
    isSupply: isSupply,
    supplyItemId: supplyItem?.id,
    supplyItemName: supplyItem?.name,
    supplyName: fields['supplyName'].text,
    supplyQuantity: fields['supplyQuantity'].text,
    supplyUnitPrice: fields['supplyUnit'].text,
    vatPercent: vat.percent,
    deductible: fields['deductible'].text,
    vatFlags: vat.flags,
    vatRateId: vat.rateId,
    foreignVat: vat.foreign(format.locale),
    vatFacts: vat.facts,
  );
  // #1449 — the reason the typed expense cannot be filed, shown in the
  // sheet; the sheet only closes on a draft the rules accept.
  String? reason(ExpenseOutcome outcome) => expenseOutcomeText(l10n, outcome);
  String? fieldOf(ExpenseOutcome outcome) => expenseOutcomeField(outcome);
  final failed = l10n.workspaceGenericError;
  // #4910 -- the sheet saves through the app's providers, not the page under it, which may be built again.
  final scope = ProviderScope.containerOf(context, listen: false);
  final submitted = await showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.moneySubmitExpense,
      submitLabel: l10n.moneySubmitPayment,
      submitKey: const ValueKey('expense-submit'),
      errorKey: const ValueKey('expense-problem'),
      onDispose: fields.dispose,
      validate: () {
        final outcome = expenseOutcome(draft()), field = fieldOf(outcome);
        final amount = _amountErrors(format, l10n, fields['amount'].text, currency);
        return {?field: reason(outcome)!, ...amount};
      },
      onSubmit: () async {
        try {
          final outcome = await scope
              .read(expensesProvider)
              .submit(workspace.id, draft());
          return reason(outcome);
        } on Object catch (e, st) {
          TraceLogger.instance.warn(
            'money',
            'submit expense failed',
            error: e,
            stackTrace: st,
          );
          return failed;
        }
      },
      builder: (context, refresh) => [
        AppAmountField(key: const ValueKey('expense-amount'),
          controller: fields['amount'],
          fieldKey: 'amount',
          label: l10n.moneyAmountLabel,
          currency: currency.code,
          allowNegative: false,
          autofocus: true,
        ),
        const FormGap(),
        DropdownButtonFormField<String>(
          key: const ValueKey('expense-sheet-money-expense-category-label'),
          initialValue: category,
          decoration: InputDecoration(
            labelText: l10n.moneyExpenseCategoryLabel,
          ),
          items: [
            for (final c in categories)
              DropdownMenuItem(value: c.code, child: Text(expenseCategoryName(l10n, c))),
          ],
          onChanged: (v) {
            category = v ?? category;
            refresh();
          },
        ),
        const FormGap(),
        AppTextField(
          controller: fields['description'],
          label: l10n.moneyDescriptionLabel,
        ),
        ...expenseVatFields(
          l10n: l10n,
          currency: currency,
          rates: vatRates,
          choice: vat,
          amount: fields['amount'].text,
          refresh: refresh,
        ),
        if (suppliesOn) ...[
          SwitchListTile(
            key: const ValueKey('expense-supply-toggle'),
            contentPadding: EdgeInsets.zero,
            title: Text(
              l10n.expenseSupplyToggle,
            ),
            subtitle: Text(
              l10n.expenseSupplyHint,
            ),
            value: isSupply,
            onChanged: (v) {
              isSupply = v;
              if (v) prefillUnit();
              refresh();
            },
          ),
          if (isSupply) ...[
            DropdownButtonFormField<ServiceItem?>(
              key: const ValueKey('expense-supply-item'),
              initialValue: supplyItem,
              decoration: InputDecoration(
                labelText: l10n.expenseSupplyItem,
              ),
              items: [
                DropdownMenuItem<ServiceItem?>(
                  child: Text(l10n.expenseSupplyNewItem),
                ),
                for (final item in existing)
                  DropdownMenuItem<ServiceItem?>(
                    value: item,
                    child: Text(item.name),
                  ),
              ],
              onChanged: (v) {
                supplyItem = v;
                refresh();
              },
            ),
            if (supplyItem == null) ...[
              const FormGap(),
              AppTextField(
                key: const ValueKey('expense-supply-name'),
                controller: fields['supplyName'],
                fieldKey: 'supplyName',
                label: l10n.expenseSupplyNewItem,
              ),
            ],
            const FormGap(),
            Row(
              children: [
                Expanded(
                  child: AppTextField(
                    key: const ValueKey('expense-supply-quantity'),
                    controller: fields['supplyQuantity'],
                    fieldKey: 'supplyQuantity',
                    keyboardType: TextInputType.number,
                    label: l10n.purchasesQuantity,
                    onChanged: (_) {
                      prefillUnit();
                      refresh();
                    },
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: AppTextField(
                    key: const ValueKey('expense-supply-unit'),
                    controller: fields['supplyUnit'],
                    fieldKey: 'supplyUnit',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    label:
                        l10n.expenseSupplyUnitPrice,
                    suffixText: currency.currencyName,
                    helper:
                        l10n.expenseSupplyUnitPriceHint,
                  ),
                ),
              ],
            ),
          ],
        ],
      ],
    ),
  );
  if (!submitted || !context.mounted) return;
  AppSnack.success(context, l10n.moneyExpensePending);
  ref.invalidate(eventsProvider);
}

/// Why the typed amount of the space's currency cannot be read (an
/// exponent, a decimal too many), under the amount field: refused, never
/// rounded. Empty when it reads.
FieldErrors _amountErrors(
  AppFormat format,
  AppLocalizations l10n,
  String text,
  MoneyFormat currency,
) {
  final problem = format
      .readAmount(text, currency: currency.code, allowNegative: false)
      .problem;
  return {
    if (problem != null)
      'amount': amountInputProblemText(
        l10n,
        problem,
        currency: currency.code,
      ),
  };
}
