// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5285 -- the Demo's transfer between its own accounts, by the server's rules
// (pair_bank_lines_v1, 1217): a debit of one account and a credit of another,
// of one amount and currency, within the matching window, each open or set
// aside alone as a transfer between own accounts, are proposed to each other,
// the bank's transfers first; paired, both are set aside as such and name each
// other, and nothing is booked. Reopening either frees both. Every refusal is
// the server's.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/money/domain/bank/bank_label_kinds.dart';
import '../../../features/money/domain/bank/bank_records.dart';
import '../../codes/dk_code.dart';
import '../../settings/setting_defaults.g.dart';
import 'bank_line_ends.dart' show DemoBankLineCloses;
import 'bank_unmatch_in.dart' show demoRequireIssueRight;

Never _refuse(String code, String message) =>
    throw PostgrestException(message: message, code: code);

/// The pair command and the undo of a pair over the Demo's bank repository.
mixin DemoBankLinePairs on DemoBankLineCloses {
  BankLineStatus changeLine(
    String lineId,
    StoredBankLine Function(StoredBankLine line) change,
  );

  /// The account a line's statement was imported into ([scope]), and its name.
  ({String scope, String name}) accountOfLine(String lineId);

  /// The space's matching window (bank.match_window_days).
  int pairWindowDays = SettingDefaults.bankMatchWindowDays;

  /// The lines paired, by request id.
  final pairs = <String, Set<String>>{};

  /// [line] as the other side of a transfer, read from its own account.
  BankPairLine pairLineOf(StoredBankLine line) => BankPairLine(
    id: line.id,
    statementId: statementOf(line.id),
    valueDate: line.valueDate,
    amountCents: line.amountCents,
    account: accountOfLine(line.id).name,
    counterpartyName: line.counterpartyName,
    kind: line.kind,
  );

  String statementOf(String lineId);

  /// Open and carrying nothing, or set aside alone as a transfer between own accounts.
  bool _alone(StoredBankLine l) =>
      l.pairedLine == null &&
      ((l.status == BankLineStatus.open && l.payments.isEmpty) ||
          (l.status == BankLineStatus.setAside &&
              l.setAside?.kind == BankSetAsideKind.ownTransfer));

  bool _fit(StoredBankLine a, StoredBankLine b) =>
      a.currency == b.currency &&
      accountOfLine(a.id).scope != accountOfLine(b.id).scope &&
      bankLinesPair(
        amountCents: a.amountCents,
        valueDate: a.valueDate,
        other: pairLineOf(b),
        windowDays: pairWindowDays,
      );

  /// [l] with the lines of the other accounts that could be its other side, the bank's transfers first.
  StoredBankLine withPairCandidates(StoredBankLine l) {
    if (!_alone(l)) return l;
    bool transfer(StoredBankLine o) =>
        o.kind == BankLineKind.transfer ||
        o.kind == BankLineKind.instantTransfer;
    int days(StoredBankLine o) =>
        o.valueDate.difference(l.valueDate).inDays.abs();
    final fit =
        [
          for (final o in allLines)
            if (o.id != l.id && _alone(o) && _fit(l, o)) o,
        ]..sort((a, b) {
          final byKind = (transfer(a) ? 0 : 1).compareTo(transfer(b) ? 0 : 1);
          if (byKind != 0) return byKind;
          final byDay = days(a).compareTo(days(b));
          return byDay != 0 ? byDay : a.id.compareTo(b.id);
        });
    return l.copyWith(pairCandidates: [for (final o in fit) pairLineOf(o)]);
  }

  @override
  Future<BankLineStatus?> pairLines(
    String lineId, {
    required String otherLineId,
    required String requestId,
  }) async {
    final line = lineOf(lineId);
    final other = lineOf(otherLineId);
    if (line.isMoneyIn || other.isMoneyIn) {
      demoRequireIssueRight(allowed: mayUnmatch());
    }
    if (pairs[requestId] case final done?) {
      if (!done.containsAll({lineId, otherLineId})) {
        _refuse(
          DkCode.dkg30,
          'this request id was already used for a different request',
        );
      }
      return line.status;
    }
    for (final l in [line, other]) {
      if (l.status == BankLineStatus.review ||
          l.status == BankLineStatus.duplicate) {
        _refuse(DkCode.dkb02, 'review this movement first');
      }
    }
    if (!_fit(line, other)) {
      _refuse(DkCode.dkb02, 'these movements are not the two sides of one transfer');
    }
    if (!_alone(line) || !_alone(other)) {
      _refuse(DkCode.dkb01, 'this movement is not open');
    }
    pairs[requestId] = {lineId, otherLineId};
    for (final (side, to) in [(line, other), (other, line)]) {
      changeLine(
        side.id,
        (l) => l.copyWith(
          status: BankLineStatus.setAside,
          end: (
            payout: null,
            setAside:
                l.setAside ??
                const BankSetAside(kind: BankSetAsideKind.ownTransfer),
          ),
          pair: (line: pairLineOf(to)),
          pairCandidates: const [],
        ),
      );
    }
    return lineOf(lineId).status;
  }

  /// Reopening either side of a pair frees both.
  @override
  Future<BankLineStatus?> reopen(
    String lineId, {
    required String reason,
    required String requestId,
  }) async {
    final other = lineOf(lineId).pairedLine?.id;
    if (other != null && lineOf(other).isMoneyIn) {
      demoRequireIssueRight(allowed: mayUnmatch());
    }
    final status = await super.reopen(
      lineId,
      reason: reason,
      requestId: requestId,
    );
    if (other != null && status == BankLineStatus.open) {
      changeLine(lineId, (l) => l.copyWith(pair: (line: null)));
      changeLine(
        other,
        (l) => l.copyWith(
          status: BankLineStatus.open,
          end: (payout: null, setAside: null),
          pair: (line: null),
        ),
      );
    }
    return status;
  }
}
