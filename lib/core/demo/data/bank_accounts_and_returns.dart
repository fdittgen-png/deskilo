// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's bank accounts (#4496, below) and #5286 -- the Demo's payment out that came back, by the server's rules
// (return_bank_line_out_v1, 1221): money in still open brings back a payment
// out of the same account, of its amount and currency, not later than it. The
// payment out is open: it reconciles its payments, or nothing. Confirmed with
// a reason, each payment it carries is unlinked, a bill's payment reversed
// with it (the bill is due again), and both lines are set aside as a payment
// that came back and name each other. Reopening either frees both. Every
// refusal is the server's.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/money/domain/bank/bank_records.dart';
import '../../codes/dk_code.dart';
import '../../text/collation.dart';
import 'bank_statement_demo_seed.dart' show DemoBankLinePairs, demoBankIban, demoSavingsIban;
import 'bank_statement_repository.dart' show FakeBankStatementRepository;

Never _refuseReturn(String code, String message) => throw PostgrestException(message: message, code: code);

/// The return command over the Demo's bank repository.
mixin DemoBankLineReturns on DemoBankLinePairs {
  /// The returns confirmed, by request id: the payment out and the money that brought it back.
  final returns = <String, ({String lineId, String returnLineId})>{};

  /// Money out of an account, open (reconciling its payments, or nothing), paired with nothing, paying back no refund.
  bool _returnable(StoredBankLine l) =>
      !l.isMoneyIn &&
      l.pairedLine == null &&
      l.invoiceId == null &&
      (l.status == BankLineStatus.open || l.status == BankLineStatus.reconciled);

  /// Money in still open and carrying nothing.
  bool _back(StoredBankLine l) =>
      l.isMoneyIn && l.status == BankLineStatus.open && l.payments.isEmpty && l.pairedLine == null;

  bool _fits(StoredBankLine out, StoredBankLine back) =>
      out.currency == back.currency &&
      out.amountCents == -back.amountCents &&
      !back.valueDate.isBefore(out.valueDate) &&
      accountOfLine(out.id).scope == accountOfLine(back.id).scope;

  /// [l] with the payments out of its account it could bring back, the nearest day first.
  StoredBankLine withReturnCandidates(StoredBankLine l) {
    if (!_back(l)) return l;
    final fit = [
      for (final o in allLines)
        if (_returnable(o) && _fits(o, l)) o,
    ]..sort((a, b) {
        final byDay = b.valueDate.compareTo(a.valueDate);
        return byDay != 0 ? byDay : a.id.compareTo(b.id);
      });
    return l.copyWith(returnCandidates: [for (final o in fit) pairLineOf(o)]);
  }

  @override
  Future<BankLineStatus?> returnLine(
    String lineId, {
    required String returnLineId,
    required String reason,
    required String requestId,
  }) async {
    if (returns[requestId] case final done?) {
      if (done.lineId != lineId || done.returnLineId != returnLineId) {
        _refuseReturn(DkCode.dkg30, 'this request id was already used for a different request');
      }
      return lineOf(lineId).status;
    }
    final said = reason.trim();
    if (said.isEmpty || said.length > bankSetAsideNoteWidth) {
      _refuseReturn(DkCode.dkb02, 'state why the payment came back');
    }
    final out = lineOf(lineId);
    final back = lineOf(returnLineId);
    for (final l in [out, back]) {
      if (l.status == BankLineStatus.review || l.status == BankLineStatus.duplicate) {
        _refuseReturn(DkCode.dkb02, 'review this movement first');
      }
    }
    if (out.isMoneyIn || !back.isMoneyIn || !_fits(out, back)) {
      _refuseReturn(DkCode.dkb02, 'this money in brings back no such payment out');
    }
    if (!_returnable(out) || !_back(back)) _refuseReturn(DkCode.dkb01, 'this movement is not open');
    // Each payment the line out carries: a bill's payment reversed with its link, any other unlinked alone.
    var step = 0;
    for (final p in [...out.payments]) {
      final each = '$requestId-${step++}';
      if (p.billPayment) {
        await reverseBillPayment(lineId, reason: said, requestId: each, paymentId: p.id);
      } else {
        await unreconcileOut(lineId, reason: said, requestId: each, paymentId: p.id);
      }
    }
    returns[requestId] = (lineId: lineId, returnLineId: returnLineId);
    for (final (side, to) in [(lineId, returnLineId), (returnLineId, lineId)]) {
      final other = pairLineOf(lineOf(to));
      changeLine(
        side,
        (l) => l.copyWith(
          status: BankLineStatus.setAside,
          end: (payout: null, setAside: BankSetAside(kind: BankSetAsideKind.returned, note: said)),
          pair: (line: other),
          pairCandidates: const [],
          returnCandidates: const [],
        ),
      );
    }
    return lineOf(lineId).status;
  }
}

// #4496 -- the Demo's bank accounts, beside its statements: the account the Demo's notification files are of (the
// IBAN they name), so its statements are imported into it; the reconciliation report's account is under a name no
// account carries, so the Demo shows a name to attach. The same rules as the server's: every name an account is known
// by is its own, and an account known by a name takes on the statements under it.

/// The one account store of a space's statements.
final _stores = Expando<FakeBankAccountRepository>('demo bank accounts');
FakeBankAccountRepository demoBankAccountsOf(FakeBankStatementRepository bank) =>
    _stores[bank] ??= FakeBankAccountRepository(bank);

class FakeBankAccountRepository implements BankAccountRepository {
  FakeBankAccountRepository(this._bank, {List<BankAccount> accounts = const []}) {
    for (final a in accounts) {
      _accounts[a.id] = a;
    }
    final of = _bank.statements.where((s) => bankAccountKey(s.account) == demoBankIban);
    if (of.isNotEmpty) {
      _accounts['demo-bank-account-1'] = BankAccount(
        id: 'demo-bank-account-1',
        name: 'Postfinance',
        iban: demoBankIban,
        currency: of.first.currency,
      );
    }
    // #5285 -- the savings account the current account transfers to.
    final savings = _bank.statements.where((s) => bankAccountKey(s.account) == demoSavingsIban);
    if (savings.isNotEmpty) {
      _accounts['demo-bank-account-savings'] = BankAccount(
        id: 'demo-bank-account-savings',
        name: 'Savings',
        iban: demoSavingsIban,
        currency: savings.first.currency,
      );
    }
  }

  final FakeBankStatementRepository _bank;
  final _accounts = <String, BankAccount>{};
  var _next = 2;

  @override
  Future<List<BankAccount>> accounts(String workspaceId) async =>
      [..._accounts.values]
        ..sort((a, b) => a.archived == b.archived ? compareNames(a.name, b.name) : (a.archived ? 1 : -1));

  @override
  Future<({String id, int attached})> save(String workspaceId, BankAccount account) async {
    if (account.name.trim().isEmpty || account.name.trim().length > bankAccountNameWidth) {
      throw const BankAccountRefused(BankAccountRefusal.name);
    }
    final iban = bankAccountKey(account.iban);
    if (iban.isNotEmpty && !RegExp(r'^[A-Z]{2}[0-9]{2}[A-Z0-9]{11,30}$').hasMatch(iban)) {
      throw const BankAccountRefused(BankAccountRefusal.iban);
    }
    final id = account.id.isEmpty ? 'demo-bank-account-${_next++}' : account.id;
    final saved = BankAccount(
      id: id,
      name: account.name.trim(),
      iban: iban,
      identifiers: account.identifiers,
      aliases: account.aliases,
      currency: account.currency,
      bookAccountId: account.bookAccountId,
      archived: account.archived,
    );
    for (final other in _accounts.values) {
      if (other.id == id || other.archived) continue;
      final taken = saved.keys.intersection(other.keys);
      if (taken.isNotEmpty) throw BankAccountRefused(BankAccountRefusal.taken, name: taken.first);
    }
    final before = (await unattached(workspaceId)).fold<int>(0, (n, u) => n + u.statements);
    _accounts[id] = saved;
    final after = (await unattached(workspaceId)).fold<int>(0, (n, u) => n + u.statements);
    return (id: id, attached: before - after);
  }

  @override
  Future<bool> archive(String workspaceId, String accountId) async {
    final a = _accounts[accountId];
    if (a == null || a.archived) return false;
    _accounts[accountId] = BankAccount(
      id: a.id,
      name: a.name,
      iban: a.iban,
      identifiers: a.identifiers,
      aliases: a.aliases,
      currency: a.currency,
      bookAccountId: a.bookAccountId,
      archived: true,
    );
    return true;
  }

  @override
  Future<List<UnattachedBankName>> unattached(String workspaceId) async {
    final counts = <(String, String), int>{};
    for (final s in _bank.statements) {
      final known = _accounts.values.any((a) => !a.archived && a.currency == s.currency && a.knownBy(s.account));
      if (!known) counts.update((s.account, s.currency), (n) => n + 1, ifAbsent: () => 1);
    }
    return [for (final e in counts.entries) UnattachedBankName(name: e.key.$1, currency: e.key.$2, statements: e.value)]
      ..sort((a, b) => compareNames(a.name, b.name));
  }
}
