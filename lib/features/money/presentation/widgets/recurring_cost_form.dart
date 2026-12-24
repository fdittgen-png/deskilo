// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Opens the form of a recurring cost the business pays: the form of recurring expenses with the payer decided.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/workspace_currency.dart';
import '../../../../core/time/clock.dart';
import '../../domain/business_contract.dart';
import '../../domain/expense_schedule.dart';
import '../../providers/bank_statement_providers.dart';
import '../../providers/expense_schedule_providers.dart';
import 'expense_schedule_create_sheet.dart';

/// The way from any page to a new recurring cost; the caller's [WidgetRef] reads and refreshes.
class RecurringCostFlow {
  const RecurringCostFlow(this._ref);

  final WidgetRef _ref;

  /// Opens the form of a new recurring cost, for [supplierId] when one is known, and lists it once it is saved.
  Future<void> add(BuildContext context, {String? supplierId}) async {
    final workspace = _ref.read(currentWorkspaceProvider).value;
    // without the right the form would turn into a person's own expense, which nobody asked for here
    if (workspace == null || !_ref.read(mayCapturePurchasesProvider)) return;
    final saved = await showCreateExpenseScheduleSheet(
      context,
      _ref,
      appFormatOf(context).moneyIn(WorkspaceCurrency.code),
      (id: workspace.id, vatRegime: workspace.vatRegime, countryCode: workspace.countryCode),
      businessPays: true,
      proposal: BusinessContractDraft(
        supplierId: supplierId,
        title: '',
        amountCents: null,
        startsOn: _ref.read(clockProvider).now(),
        unit: ScheduleUnit.month,
      ),
    );
    if (saved && _ref.context.mounted) _ref.invalidate(expenseSchedulesProvider(workspace.id));
  }
}
