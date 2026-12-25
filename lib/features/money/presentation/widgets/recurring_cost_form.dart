// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Opens the form of a recurring cost the business pays: the form of recurring expenses with the payer decided.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/workspace_currency.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../domain/bank/bank_expected.dart';
import '../../domain/bank/bank_records.dart' show BankBillProposal;
import '../../domain/business_contract.dart';
import '../../domain/expense_schedule.dart';
import '../../domain/recurring_cost.dart';
import '../../providers/bank_statement_providers.dart';
import '../../providers/expense_schedule_providers.dart';
import 'bank_out_expected.dart' show recordExpectedBill;
import 'expense_schedule_create_sheet.dart';
import 'payee_supplier.dart';
import 'recurring_cost_existing.dart';
import 'supplier_order_defaults.dart';

/// What is known where a recurring cost is started: at a supplier, a bill or a debit.
typedef RecurringCostFacts = ({String? supplierId, String title, int? amountCents, DateTime? startsOn});

/// What happens with the running contract a person names instead of a new one. True once something was saved.
typedef RunningCostMatch = Future<bool> Function(BuildContext context, RecurringCost cost);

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
  /// it is saved. True then. A supplier with a running contract is asked about first: the one the person names goes to
  /// [onMatch], or its own page opens where there is no bill to match.
  Future<bool> add(BuildContext context, {String? supplierId, RecurringCostFacts? facts, RunningCostMatch? onMatch}) async {
    final workspace = _ref.read(currentWorkspaceProvider).value;
    // without the right the form would turn into a person's own expense, which nobody asked for here
    if (workspace == null || !_ref.read(mayCapturePurchasesProvider)) return false;
    if (facts?.supplierId ?? supplierId case final supplier?) {
      final running = await _running(context, workspace.id, supplier);
      if (running == null || !context.mounted) return false;
      final answer = running.isEmpty ? (cost: null) : await askRunningCost(context, running);
      if (answer == null || !context.mounted) return false;
      if (answer.cost case final cost?) return (onMatch ?? _openCost)(context, cost);
    }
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
    if (saved && _ref.context.mounted) unawaited(savedTo(_ref, const ['expense_schedules']));
    return saved;
  }

  /// The contracts of [supplierId] that are not ended; null once it was said that they could not be read, so that nobody
  /// enters a contract twice without being asked.
  Future<List<RecurringCost>?> _running(BuildContext context, String workspaceId, String supplierId) async {
    List<RecurringCost>? running;
    await runGuarded(
      context,
      domain: 'money',
      message: 'the running contracts were not read',
      errorText: context.l10n.recurringCostRunningUnread,
      action: () async => running = await _ref.read(runningCostsProvider).runningOf(workspaceId, supplierId),
    );
    return running;
  }

  /// The open period of [cost] nearest [day], for a bill of [supplier]. Null once it was said that every period has its
  /// bill, or that the periods could not be read.
  Future<ExpectedOccurrence?> openPeriod(BuildContext context, RecurringCost cost, DateTime day, {String supplier = ''}) async {
    ExpectedOccurrence? period;
    final read = await runGuarded(
      context,
      domain: 'money',
      message: 'the periods of the contract were not read',
      errorText: context.l10n.recurringCostPeriodsUnread,
      action: () async => period = await _ref.read(recurringCostMatchingProvider).openPeriod(cost, day, supplier: supplier),
    );
    if (read && period == null && context.mounted) AppSnack.info(context, context.l10n.recurringCostAllMatched(cost.title));
    return period;
  }

  /// Opens the page of [cost], where its periods are matched to bills.
  static Future<bool> _openCost(BuildContext context, RecurringCost cost) async {
    openRecordFrom(context, '${Routes.moneyRecurringCosts}/${cost.id}');
    return false;
  }

  /// Opens the form with what the open debit of [proposal] says: whom it went to, its amount and its day. For a running
  /// contract the bill is recorded from the debit instead, for the open period nearest its day. True once either is saved.
  Future<bool> addFrom(BuildContext context, String workspaceId, BankBillProposal proposal) async {
    final known = await supplierOfPayee(_ref, workspaceId, proposal);
    if (!context.mounted) return false;
    final facts = (supplierId: known, title: proposal.counterpartyName, amountCents: proposal.grossCents, startsOn: proposal.day);
    return add(
      context,
      facts: facts,
      onMatch: (context, cost) async {
        final period = await openPeriod(context, cost, proposal.day, supplier: proposal.counterpartyName);
        if (period == null || !context.mounted) return false;
        return await recordExpectedBill(context, workspaceId, proposal, period) != null;
      },
    );
  }
}

/// "This comes back regularly": the button that starts a recurring cost with the [facts] known where it stands. Nothing for
/// a person who may not enter one.
class RecurringCostStart extends ConsumerWidget {
  const RecurringCostStart({required this.keyName, required this.facts, this.onMatch, super.key});

  /// The key of the button.
  final String keyName;

  /// What is known here, read when the button is pressed.
  final RecurringCostFacts Function() facts;

  /// What happens with a running contract of the supplier; null: its own page opens.
  final RunningCostMatch? onMatch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.scheduledExpenses);
    if (!on || !ref.watch(mayCapturePurchasesProvider)) return const SizedBox.shrink();
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        key: ValueKey(keyName),
        onPressed: () => unawaited(RecurringCostFlow(ref).add(context, facts: facts(), onMatch: onMatch)),
        icon: const Icon(Icons.event_repeat_outlined),
        label: Text(context.l10n.recurringCostComesBack),
      ),
    );
  }
}
