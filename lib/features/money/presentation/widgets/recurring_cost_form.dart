// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Opens the form of a recurring cost the business pays: the form of recurring expenses with the payer decided.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/workspace_currency.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../domain/bank/bank_records.dart' show BankBillProposal;
import '../../domain/business_contract.dart';
import '../../domain/expense_schedule.dart';
import '../../providers/bank_statement_providers.dart';
import '../../providers/expense_schedule_providers.dart';
import 'expense_schedule_create_sheet.dart';
import 'payee_supplier.dart';
import 'supplier_order_defaults.dart';

/// What is known where a recurring cost is started: at a supplier, a bill or a debit.
typedef RecurringCostFacts = ({String? supplierId, String title, int? amountCents, DateTime? startsOn});

/// The way from any page to a new recurring cost; the caller's [WidgetRef] reads and refreshes.
class RecurringCostFlow {
  const RecurringCostFlow(this._ref);

  final WidgetRef _ref;

  /// The flow for a person who may enter a recurring cost of the business; null for others and while it is switched off.
  static RecurringCostFlow? allowed(WidgetRef ref) =>
      ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.scheduledExpenses) && ref.read(mayCapturePurchasesProvider)
      ? RecurringCostFlow(ref)
      : null;

  /// Opens the form of a new recurring cost, with [facts] or the [supplierId] alone when they are known, and lists it once
  /// it is saved. True then.
  Future<bool> add(BuildContext context, {String? supplierId, RecurringCostFacts? facts}) async {
    final workspace = _ref.read(currentWorkspaceProvider).value;
    // without the right the form would turn into a person's own expense, which nobody asked for here
    if (workspace == null || !_ref.read(mayCapturePurchasesProvider)) return false;
    final saved = await showCreateExpenseScheduleSheet(
      context,
      _ref,
      appFormatOf(context).moneyIn(WorkspaceCurrency.code),
      (id: workspace.id, vatRegime: workspace.vatRegime, countryCode: workspace.countryCode),
      businessPays: true,
      proposal: BusinessContractDraft(
        supplierId: facts?.supplierId ?? supplierId,
        title: facts?.title ?? '',
        amountCents: facts?.amountCents,
        startsOn: facts?.startsOn ?? SupplierOrderDefaults.today(_ref),
        unit: ScheduleUnit.month,
      ),
    );
    if (saved && _ref.context.mounted) _ref.invalidate(expenseSchedulesProvider(workspace.id));
    return saved;
  }

  /// Opens the form with what the open debit of [proposal] says: whom it went to, its amount and its day.
  Future<bool> addFrom(BuildContext context, String workspaceId, BankBillProposal proposal) async {
    final known = await supplierOfPayee(_ref, workspaceId, proposal);
    if (!context.mounted) return false;
    final facts = (supplierId: known, title: proposal.counterpartyName, amountCents: proposal.grossCents, startsOn: proposal.day);
    return add(context, facts: facts);
  }
}

/// "This comes back regularly": the button that starts a recurring cost with the [facts] known where it stands. Nothing for
/// a person who may not enter one.
class RecurringCostStart extends ConsumerWidget {
  const RecurringCostStart({required this.keyName, required this.facts, super.key});

  /// The key of the button.
  final String keyName;

  /// What is known here, read when the button is pressed.
  final RecurringCostFacts Function() facts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.scheduledExpenses);
    if (!on || !ref.watch(mayCapturePurchasesProvider)) return const SizedBox.shrink();
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        key: ValueKey(keyName),
        onPressed: () => unawaited(RecurringCostFlow(ref).add(context, facts: facts())),
        icon: const Icon(Icons.event_repeat_outlined),
        label: Text(context.l10n.recurringCostComesBack),
      ),
    );
  }
}
