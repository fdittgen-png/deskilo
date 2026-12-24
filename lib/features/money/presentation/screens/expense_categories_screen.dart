// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4512 -- Master data › Expense categories: the categories an expense or a receipt is filed under, as the business keeps them.
// The owner adds one, renames one, puts them in order and retires one that is no longer used (it stays on what was filed under
// it, and can be brought back). Nothing is deleted.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/decimal_input.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/expense_category_commands.dart';
import '../../domain/expense_category.dart';
import '../../providers/bank_statement_providers.dart' show currentWorkspaceProvider;
import '../../providers/credit_providers.dart' show businessChargesVatProvider;
import '../../providers/expense_category_providers.dart';
import '../expense_category_names.dart';
import '../vat_tax_point_labels.dart' show vatWords;
import '../widgets/ordered_names_table.dart';
import '../widgets/vat_rate_editor.dart' show vatPercentText;

/// What the refusal of a change says.
String _problemText(AppLocalizations l10n, ExpenseCategoryProblem problem) => switch (problem) {
  ExpenseCategoryProblem.nameTaken => l10n.expenseCategoryNameTaken,
  ExpenseCategoryProblem.nameRequired => l10n.expenseCategoryNameRequired,
  ExpenseCategoryProblem.failed => l10n.expenseCategorySaveFailed,
};

class ExpenseCategoriesScreen extends ConsumerWidget {
  const ExpenseCategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    // #4795 slice 3 -- a Records page: the categories in the business's order, "New category" in the bar
    return MasterListPage(
      title: l10n.expenseCategoriesTitle,
      intro: l10n.expenseCategoriesSubtitle,
      create: ListNew(
        key: const ValueKey('expense-category-add'),
        label: l10n.expenseCategoryAdd,
        onPressed: workspace == null ? null : () => _Editor.open(context, ref, workspace.id, null),
      ),
      actions: [HelpDot(l10n.expenseCategoriesTitle, anchor: MoneyHelpAnchor.moneyExpenseCategories)],
      table: workspace == null ? const LoadingView() : _table(context, ref, workspace.id),
    );
  }

  Widget _table(BuildContext context, WidgetRef ref, String workspaceId) {
    final commands = ref.read(expenseCategoryCommandsProvider);
    Future<void> done(ExpenseCategoryProblem? problem) async {
      if (context.mounted) await _Editor.done(context, ref, workspaceId, problem);
    }

    return OrderedNamesTable<ExpenseCategory>(
      prefix: 'expense-category',
      read: ref.watch(expenseCategoriesProvider(workspaceId)),
      of: (c) => (id: c.id, name: expenseCategoryName(context.l10n, c), builtIn: c.builtIn, retired: c.retired),
      empty: Text(context.l10n.expenseCategoriesEmpty, key: const ValueKey('expense-categories-none')),
      changes: OrderedNameChanges(
        open: (c) => _Editor.open(context, ref, workspaceId, c),
        move: (active, from, to) async => done(await commands.move(workspaceId, active, from, to)),
        retire: (c, {required retired}) async => done(await commands.setRetired(workspaceId, c.id, retired: retired)),
        retry: () => ref.invalidate(expenseCategoriesProvider(workspaceId)),
      ),
    );
  }
}

/// What the page does: the task of a category, and what the server refused of a change.
abstract final class _Editor {
  /// Says what the server refused, and reads the list again.
  static Future<void> done(BuildContext context, WidgetRef ref, String workspaceId, ExpenseCategoryProblem? problem) async {
    ref.invalidate(expenseCategoriesProvider(workspaceId));
    if (problem != null && context.mounted) AppSnack.error(context, _problemText(context.l10n, problem));
  }

  static const _vatRate = 'categoryVatRate';
  static const _deductible = 'categoryDeductible';

  /// The usual VAT as it is typed, and which of the two is no number.
  static ({CategoryVat vat, bool rateUnread, bool deductibleUnread}) _vatOf(FormControllers fields) {
    double? percentIn(String key) => parseDecimalInput(fields.text(key).trim(), grouping: false)?.toDouble();
    bool notANumber(String key) => fields.text(key).trim().isNotEmpty && percentIn(key) == null;
    return (
      vat: (ratePercent: percentIn(_vatRate), deductiblePercent: percentIn(_deductible)),
      rateUnread: notANumber(_vatRate),
      deductibleUnread: notANumber(_deductible),
    );
  }

  /// What is wrong with the usual VAT, under its own field.
  static Map<String, String> _vatErrors(AppLocalizations l10n, FormControllers fields) {
    final typed = _vatOf(fields);
    final outside = categoryVatProblems(typed.vat);
    return {
      if (typed.rateUnread || outside.rate) _vatRate: l10n.expenseCategoryBadVatRate,
      if (typed.deductibleUnread || outside.deductible) _deductible: l10n.expenseInvalidDeductible,
    };
  }

  /// One optional percent of the category.
  static Widget _percentField(FormControllers fields, String key, {required String label, required String helper}) => AppTextField(
    key: ValueKey(key == _vatRate ? 'expense-category-vat-rate' : 'expense-category-deductible'),
    controller: fields[key],
    fieldKey: key,
    label: label,
    helper: helper,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
  );

  /// Opens the task of [category], or of a new one: its name and, where the business charges VAT, the VAT its bills usually have.
  static Future<void> open(BuildContext context, WidgetRef ref, String workspaceId, ExpenseCategory? category) async {
    final l10n = context.l10n;
    final commands = ref.read(expenseCategoryCommandsProvider);
    // a business without VAT has no rate to give a category: what one holds stays
    final asksVat = ref.read(businessChargesVatProvider);
    String percent(double? value) => value == null ? '' : vatPercentText(value, locale: l10n.localeName);
    final fields = FormControllers({
      'categoryName': category?.label ?? '',
      _vatRate: percent(category?.vatRatePercent),
      _deductible: percent(category?.deductiblePercent),
    });
    await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: category == null ? l10n.expenseCategoryNewTitle : l10n.expenseCategoryEditTitle,
        submitLabel: MaterialLocalizations.of(ref.context).saveButtonLabel,
        submitKey: const ValueKey('expense-category-save'),
        onDispose: fields.dispose,
        validate: () => {
          if (fields.text('categoryName').trim().isEmpty && !(category?.builtIn ?? false)) 'categoryName': l10n.expenseCategoryNameRequired,
          if (asksVat) ..._vatErrors(l10n, fields),
        },
        onSubmit: () async {
          final problem = await commands.save(workspaceId, id: category?.id, label: fields.text('categoryName'), vat: asksVat ? _vatOf(fields).vat : null);
          ref.invalidate(expenseCategoriesProvider(workspaceId));
          return problem == null ? null : _problemText(l10n, problem);
        },
        builder: (context, refresh) => [
          AppTextField(
            key: const ValueKey('expense-category-name'),
            controller: fields['categoryName'],
            fieldKey: 'categoryName',
            label: l10n.expenseCategoryName,
            helper: l10n.expenseCategoryNameHint,
            autofocus: true,
          ),
          if (asksVat) ...[
            const FormGap(),
            _percentField(fields, _vatRate, label: vatWords(l10n).expenseCategoryVatRate, helper: vatWords(l10n).expenseCategoryVatRateHint),
            const FormGap(),
            _percentField(fields, _deductible, label: vatWords(l10n).expenseCategoryDeductible, helper: vatWords(l10n).expenseCategoryDeductibleHint),
          ],
        ],
      ),
    );
  }
}
