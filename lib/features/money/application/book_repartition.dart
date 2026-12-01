// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1532 / #1449 — sharing a cost is two writes, and their ORDER is the
// decision.
//
// The wizard distributed the expense and then, if the owner ticked
// "remember", saved the rule. The two cannot be merged: the rule is
// workspace configuration, the distribution is a ledger line per member
// and its own validation event. So one of them can always be left
// behind, and the only question is which.
//
// Booking first was the wrong answer. A failure to save the rule left
// the expense ALREADY DISTRIBUTED, with the sheet still open on the same
// amounts and a message saying it had gone wrong — press Book again and
// every member is charged twice.
//
// The rule goes first. Its leftover is a remembered preference, which is
// what the owner asked for anyway, and the money is still unbooked, so
// pressing Book again books it exactly once.
//
// ADR 0024's shape, like `record_payment.dart`: pure Dart with the
// repository handed in, because the order is the whole behaviour and a
// rule that only a widget can exercise is a rule nothing checks.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/billing_rules_repository.dart';
import '../domain/expense_repository.dart';
import '../domain/workspace_status.dart';

/// Distributed. [id] is the repartition; [ruleRemembered] says whether
/// the rule was also saved for next time.
final class RepartitionBooked {
  const RepartitionBooked({required this.id, required this.ruleRemembered});
  final String id;
  final bool ruleRemembered;
}

/// Nothing was written at all, because the rule could not be saved: the
/// refusal's cause, so the caller can say "nothing happened" — true only
/// because the rule is written first.
final class _RepartitionNotBooked implements TypedRefusal {
  const _RepartitionNotBooked(this.error);
  final Object error;

  @override
  String toString() => '_RepartitionNotBooked($error)';
}

/// Whether [outcome] is a repartition refused because its rule could not be
/// saved (nothing was distributed).
bool isRepartitionNotBooked(CommandOutcome<RepartitionBooked> outcome) =>
    outcome is CommandRefused<RepartitionBooked> &&
    outcome.refusal.cause is _RepartitionNotBooked;

/// Saves [rule] when [remember], then distributes [amountCents] across
/// [shares].
///
/// Throws whatever the distribution throws: by then the money is the
/// caller's problem to report, and the rule — if any — is a harmless
/// leftover. Only the rule's own failure is folded into an outcome,
/// because that is the one that must leave nothing behind.
/// Sharing a cost, as the decisions behind it.
///
/// A class behind a provider rather than a free function (#1449): the
/// free form left every caller resolving the repository to hand it over,
/// so the widgets stayed counted and the point of the extraction was
/// only half made.
class Repartitions {
  const Repartitions(this._expenses, this._rules);

  final ExpenseRepository _expenses;
  final BillingRulesRepository _rules;

  /// Distributes [shares], then says whether they BOOKED or were merely
  /// FILED awaiting a validation rule.
  ///
  /// The second half is a decision and not a formality: the server
  /// answers one of two things, and which one changes what the person
  /// is told — *shares booked, they appear on the next usage invoice*
  /// against *shares filed, they book once validated*. The sheet
  /// discovered it by re-reading what it had just written, which is
  /// exactly the derivation that belongs with the rule rather than in a
  /// widget.
  Future<DistributedExpense> distribute({
    required String workspaceId,
    required String title,
    required int amountCents,
    required RepartitionMethod method,
    required String period,
    required List<RepartitionShare> shares,
  }) async {
    final id = await _expenses.distributeExpense(
      workspaceId: workspaceId,
      title: title,
      amountCents: amountCents,
      method: method,
      period: period,
      shares: shares,
    );
    final filed = (await _expenses.fetchExpenseRepartitions(workspaceId))
        .where((r) => r.id == id)
        .firstOrNull;
    return DistributedExpense(id: id, pending: filed?.isPending ?? false);
  }

  /// The wizard's path: remember the rule, then move the money.
  Future<CommandOutcome<RepartitionBooked>> book({
    required String workspaceId,
    required String title,
    required int amountCents,
    required String period,
    required RepartitionRule rule,
    required List<RepartitionShare> shares,
    bool remember = true,
  }) =>
      _unlessRefused(_rememberRule(workspaceId, rule, remember: remember), () => runCommand(
          () async => RepartitionBooked(
            id: await _expenses.distributeExpense(workspaceId: workspaceId, title: title, amountCents: amountCents,
                method: rule.method, period: period, shares: shares),
            ruleRemembered: remember,
          ),
          what: 'repartition not distributed'),
      );

  /// The refusal when there is one; otherwise the money moves.
  static Future<CommandOutcome<RepartitionBooked>> _unlessRefused(
    Future<CommandRefused<RepartitionBooked>?> refused,
    Future<CommandOutcome<RepartitionBooked>> Function() distribute,
  ) async =>
      await refused ?? await distribute();

  /// Saves [rule] when it is to be remembered. A failure is the refusal
  /// [book] returns: nothing has been distributed yet, so nothing is
  /// half-done. The error is carried out in the outcome and the caller
  /// reports it.
  Future<CommandRefused<RepartitionBooked>?> _rememberRule(
    String workspaceId,
    RepartitionRule rule, {
    required bool remember,
  }) async {
    if (!remember) return null;
    try {
      await _rules.setRepartitionRule(workspaceId, rule);
      return null;
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'rule not saved', error: e, stackTrace: st);
      return CommandRefused(Refusal(cause: _RepartitionNotBooked(e)));
    }
  }
}

/// A cost that reached the ledger, and whether it is waiting on a
/// validation rule before it counts.
class DistributedExpense {
  const DistributedExpense({required this.id, required this.pending});

  final String id;

  /// True when a validation policy holds the shares until somebody
  /// decides. The words a person reads depend on it.
  final bool pending;
}
