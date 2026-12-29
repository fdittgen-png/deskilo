// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Money in that may be cash of a till: the closings whose cash is still on its
// way, each matched with one press, and the undo of the deposits the movement
// carries already.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/bank_till_deposit_commands.dart';
import '../../domain/bank/bank_records.dart';
import 'bank_line_dialogs.dart';

/// What the person chose: a [deposit] to match, [undo] of what the movement carries, or neither to decide otherwise.
typedef BankTillDepositChoice = ({TillDeposit? deposit, bool undo});

/// The cash of [deposit] as every list names it: its till and its day.
String bankTillDepositName(AppLocalizations l10n, TillDeposit deposit, String Function(DateTime day) date) =>
    l10n.bankTillDeposit(deposit.till, date(deposit.day));

/// Asks which cash of a till [line] is. Null: closed.
Future<BankTillDepositChoice?> showBankTillDepositDialog(BuildContext context, StoredBankLine line) =>
    showAppDialog<BankTillDepositChoice>(
      context: context,
      builder: (context) {
        final l10n = context.l10n;
        final money = line.tillMoney;
        final left = line.leftBesideTillCents;
        final amount = appFormatOf(context).moneyIn(line.currency).formatMinor;
        void answer({TillDeposit? deposit, bool undo = false}) =>
            Navigator.of(context).pop<BankTillDepositChoice>((deposit: deposit, undo: undo));
        return AlertDialog(
          title: Text(l10n.bankTillDepositTitle),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.bankTillDepositBody),
                const FormGap.small(),
                for (final d in money.deposits) BankTillDepositTile(deposit: d, currency: line.currency),
                if (money.carries && left > 0) ...[
                  Text(l10n.bankLineLeftToMap(amount(left), amount(line.amountCents))),
                  const FormGap.small(),
                ],
                for (final d in money.candidates)
                  BankTillDepositTile(deposit: d, currency: line.currency, onTap: () => answer(deposit: d)),
              ],
            ),
          ),
          actions: [
            TextButton(
              key: const ValueKey('bank-till-cancel'),
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.commonCancel),
            ),
            if (money.carries)
              TextButton(
                key: const ValueKey('bank-till-undo'),
                onPressed: () => answer(undo: true),
                child: Text(l10n.bankTillDepositUndo),
              ),
            // Beside cash of a till the server takes nothing but an income.
            if (!money.carries || left > 0)
              TextButton(
                key: const ValueKey('bank-till-else'),
                onPressed: answer,
                child: Text(money.carries ? l10n.bankTillDepositRest : l10n.bankPairElse),
              ),
          ],
        );
      },
    );

/// What [askBankTillDeposit] came to: [decided] when the person matched or undid something ([write]) or closed it; not
/// when they decide otherwise, or nothing was asked.
typedef BankTillDepositAnswer = ({bool decided, Future<void> Function()? write});

/// The cash of a till that [line] is: [chosen] beside the movement at the desk, else asked where the movement carries
/// some, where one closing stands out, or where the person said so ([wanted]).
/// [shownBeside]: the one that stands out is offered beside the movement already.
Future<BankTillDepositAnswer> askBankTillDeposit(
  BuildContext context,
  StoredBankLine line, {
  required BankTillDepositCommands commands,
  TillDeposit? chosen,
  bool shownBeside = false,
  bool wanted = false,
}) async {
  final money = line.tillMoney;
  final requestId = newRequestId();
  BankTillDepositAnswer match(TillDeposit deposit) => (
    decided: true,
    write: () => commands.match(line, sessionId: deposit.sessionId, requestId: requestId),
  );
  if (chosen != null) return match(chosen);
  if (!money.carries && !wanted && (money.suggested == null || shownBeside)) return (decided: false, write: null);
  // Fully taken there is one thing left to do: its undo.
  if (line.status != BankLineStatus.matched) {
    final choice = await showBankTillDepositDialog(context, line);
    if (choice == null || !context.mounted) return (decided: true, write: null);
    if (choice.deposit case final deposit?) return match(deposit);
    if (!choice.undo) return (decided: false, write: null);
  }
  final why = await showBankUndoDialog(context, ask: const BankUndoAsk(link: BankLinkUndo.tillDeposit));
  return (
    decided: true,
    write: why == null ? null : () => commands.undo(line, reason: why.reason, requestId: requestId),
  );
}

/// The cash of one closing a movement carries, or could be: a press on it matches the movement.
class BankTillDepositTile extends StatelessWidget {
  const BankTillDepositTile({required this.deposit, required this.currency, this.onTap, super.key});

  final TillDeposit deposit;
  final String currency;

  /// Null for a deposit the movement carries already, and while a decision is sent.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final amount = format.moneyIn(currency).formatMinor;
    final carried = deposit.matchId != null;
    return ListTile(
      key: ValueKey(carried ? 'bank-till-carried-${deposit.sessionId}' : 'bank-till-deposit-${deposit.sessionId}'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(carried ? Icons.check : Icons.point_of_sale_outlined),
      title: Text(bankTillDepositName(l10n, deposit, format.dates(DateShape.date).format)),
      subtitle: deposit.suggested ? Text(l10n.bankTillDepositSuggested) : null,
      trailing: Text(amount(carried ? deposit.amountCents : deposit.leftCents)),
      onTap: onTap,
    );
  }
}
