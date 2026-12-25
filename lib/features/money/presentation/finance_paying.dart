// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3556 (1b) — paying from My finances, online or as "I have paid": what is selected, or one invoice from its own line. The
// page has these acts, so that its panel, the bar of a phone and each document start the same ones, and a payment goes on
// when the bar that started it is gone.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../domain/finance_overview.dart';
import '../domain/finance_selection.dart';
import '../domain/payment_claims.dart';
import '../providers/finance_overview_provider.dart';
import '../providers/finance_selection_provider.dart';
import 'claim_refusal_text.dart';
import 'finance_host_unavailable.dart';
import 'screens/money_online_payment.dart';
import 'widgets/finance_selection_confirm.dart';

mixin FinancePaying<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  bool _paying = false;

  /// Whether a payment is on its way: no other is started meanwhile.
  bool get paying => _paying;

  /// Pays the oldest month of [selection] online, after its confirmation: one provider checkout per tap; the other months
  /// stay selected.
  void payOnline(FinanceSelection selection) => unawaited(_run(() => _pay(selection)));

  /// Declares [selection] paid, one declaration per month, after its one confirmation.
  void declarePaid(FinanceSelection selection) => unawaited(_run(() => _declare(selection)));

  Future<void> _run(Future<void> Function() action) async {
    if (_paying) return;
    setState(() => _paying = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  Future<void> _pay(FinanceSelection selection) async {
    final commands = ref.read(financeSelectionCommandsProvider);
    if (_tooMany(selection)) return;
    final confirmed = await confirmFinanceSelection(context, selection, declare: false);
    if (confirmed != true || !mounted) return;
    final captured = await commands.capture(selection);
    if (captured == null) {
      if (mounted) _unavailable(selection, () => payOnline(selection));
      return;
    }
    try {
      if (!mounted) return;
      // #4165 — invoices without a month are one payment, whatever their
      // issue dates; monthly ones are paid a month at a time.
      final first = selection.isStandalone ? null : selection.months.first;
      final paid = first?.invoices ?? selection.invoices;
      final started = await MoneyOnlinePayment(this, ref).pay(
        first?.cents ?? selection.cents,
        first?.period ?? '',
        invoiceIds: [for (final i in paid) i.id],
        captured: captured,
        standalone: selection.isStandalone,
      );
      if (started) ref.read(financeSelectionControllerProvider.notifier).remove(paid);
    } finally {
      captured.release();
    }
    // refused, failed or started: the documents are read again either way
    await refreshMyFinances(ref);
  }

  /// A month over the payment function's limit is said before anything is sent.
  bool _tooMany(FinanceSelection selection) {
    if (selection.isStandalone
        ? selection.count <= maxClaimedInvoices
        : selection.months.every((m) => m.invoices.length <= maxClaimedInvoices)) {
      return false;
    }
    AppSnack.error(context, context.l10n.financesTooManyInvoices(maxClaimedInvoices));
    return true;
  }

  /// The business of [selection] could not be reached or verified: nothing was sent, and the person may try again ([retry]).
  void _unavailable(FinanceSelection selection, VoidCallback retry) => showFinanceHostUnavailable(
    context,
    selection.workspaceName ?? '',
    retry: () {
      if (mounted) retry();
    },
  );

  /// Tries the declaration of [selection] again without what was [recorded], as the overview reads its invoices NOW: a month
  /// that reached the business is never declared twice, and what is no longer to pay is left out.
  void _declareAgain(FinanceSelection selection, List<SelectionMonth> recorded) {
    if (!mounted) return;
    final left = selection.without(recorded.expand((month) => month.invoices));
    // empty-ok: an overview that is not read names nothing to declare
    final now = ref.read(financeOverviewProvider).value?.invoices ?? const <FinanceInvoice>[];
    final again = FinanceSelection([
      for (final i in now)
        if (left.holds(i) && FinanceSelection.selectable(i)) i,
    ]);
    if (!again.isEmpty) declarePaid(again);
  }

  /// A declaration that stopped, said as what it did: the months recorded before it and the months not, with why; nothing
  /// recorded reads as the refusal or as a business that could not be reached. The host being lost offers to try again.
  void _declareStopped(
    FinanceSelection selection, {
    required List<SelectionMonth> recorded,
    required ClaimRefusal? refused,
  }) {
    final l10n = context.l10n;
    final business = selection.workspaceName ?? '';
    void again() => _declareAgain(selection, recorded);
    if (recorded.isEmpty) {
      if (refused != null) {
        AppSnack.error(context, claimRefusalText(l10n, refused));
      } else {
        _unavailable(selection, again);
      }
      return;
    }
    String months(Iterable<String> periods) => periods.map((p) => monthLabel(context, p)).join(', ');
    final done = {for (final m in recorded) m.period};
    AppSnack.error(
      context,
      l10n.financesDeclaredPart(
        months(done),
        months([
          for (final m in selection.months)
            if (!done.contains(m.period)) m.period,
        ]),
        refused != null ? claimRefusalText(l10n, refused) : l10n.financesBusinessUnavailableOpen(business),
      ),
      action: refused != null
          ? null
          : SnackBarAction(key: const ValueKey('finance-declare-retry'), label: l10n.commonRetry, onPressed: again),
    );
  }

  /// A refusal is said in its own words, with the months recorded before it, and leaves what is still to declare selected.
  Future<void> _declare(FinanceSelection selection) async {
    final l10n = context.l10n;
    final commands = ref.read(financeSelectionCommandsProvider);
    if (_tooMany(selection)) return;
    // #5212 — the confirmation asks the day the person paid.
    final paidOn = await confirmFinanceDeclaration(context, selection);
    if (paidOn == null || !mounted) return;
    ClaimRefusal? refused;
    bool? done;
    final recorded = <SelectionMonth>[];
    await runGuarded(
      context,
      domain: 'money',
      message: 'declare selected invoices failed',
      errorText: l10n.financesDeclareFailed,
      action: () async {
        try {
          done = await commands.declare(
            selection,
            paidOn: paidOn,
            onRecorded: (m) {
              recorded.add(m);
              ref.read(financeSelectionControllerProvider.notifier).remove(m.invoices);
            },
          );
        } on ClaimRefused catch (r, st) {
          TraceLogger.instance.warn('money', 'payment claim refused: ${r.reason.code}', error: r, stackTrace: st);
          refused = r.reason;
        }
      },
    );
    await refreshMyFinances(ref);
    if (!mounted) return;
    if (refused != null || done == false) {
      _declareStopped(selection, recorded: recorded, refused: refused);
    } else if (done == true) {
      AppSnack.success(context, l10n.financesDeclaredSent(selection.workspaceName ?? ''));
    }
  }
}
