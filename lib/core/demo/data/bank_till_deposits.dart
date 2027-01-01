// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Cash of a till that arrives at the Demo's bank, with the refusals of match_bank_line_till_deposit_v1 and
// unmatch_bank_line_till_deposit_v1.
import '../../codes/dk_code.dart';
import 'bank_line_ends.dart';
import 'bank_line_receipts.dart';
import 'bank_supplier_refunds.dart';
import 'bank_unmatch_in.dart' show demoBooksClosedOn;
import 'demo_bank_domain.dart';

/// The deposits of the tills on the Demo's bank movements.
mixin DemoBankTillDeposits on DemoBankLineEnds, DemoBankLineReceipts, DemoBankSupplierRefunds {
  /// What the tills of the space sent to the bank, each closing with its whole amount, wired by the space.
  List<TillDeposit> Function() tillCash = () => const [];

  /// The currency the tills count in, wired by the space.
  String Function() tillCurrency = () => 'EUR';

  final _depositRequests = <String, String>{};

  /// What of the cash [sent] by a closing no movement brought yet.
  int _onItsWay(TillDeposit sent) => allLines
      .expand((l) => l.tillMoney.deposits)
      .where((d) => d.sessionId == sent.sessionId)
      .fold(sent.amountCents, (left, d) => left - d.amountCents);

  /// [line], money in still open, with the cash of the tills it could be: the same amount first, then the latest day.
  StoredBankLine withTillDeposits(StoredBankLine line) {
    final free = line.isMoneyIn && line.status == BankLineStatus.open && receiptsOf(line).isEmpty;
    final left = free ? leftOnLine(line) : 0;
    if (left <= 0 || line.supplierMoney.refunds.isNotEmpty || line.currency != tillCurrency() || !mayUnmatch()) {
      return line.copyWith(
        tillMoney: BankTillMoney(
          deposits: line.tillMoney.deposits,
          cards: line.tillMoney.cards,
          recorded: line.tillMoney.recorded,
        ),
      );
    }
    final open = [for (final d in tillCash()) if (_onItsWay(d) case final cents when cents > 0) (sent: d, left: cents)];
    final same = open.where((o) => o.left == left).length;
    int far(int cents) => cents == left ? 0 : 1;
    open.sort((a, b) {
      final byAmount = far(a.left).compareTo(far(b.left));
      return byAmount != 0 ? byAmount : b.sent.day.compareTo(a.sent.day);
    });
    return line.copyWith(
      supplierMoney: line.tillMoney.carries ? const BankSupplierMoney() : null,
      tillMoney: BankTillMoney(
        cards: line.tillMoney.cards,
        recorded: line.tillMoney.recorded,
        deposits: line.tillMoney.deposits,
        candidates: [
          for (final o in open)
            TillDeposit(
              sessionId: o.sent.sessionId,
              till: o.sent.till,
              day: o.sent.day,
              leftCents: o.left,
              amountCents: o.left < left ? o.left : left,
              suggested: o.left == left && same == 1 && !o.sent.day.isAfter(line.valueDate),
            ),
        ],
      ),
    );
  }

  /// The movement [lineId] for who matches money in, and whether [requestId] did [asked] to it before.
  ({StoredBankLine line, bool done}) _asked(String lineId, String requestId, String asked) {
    if (!mayUnmatch()) demoBankRefuse(DkCode.dkn01, 'you may not do this for the bank statements');
    final before = _depositRequests[requestId];
    if (before != null && before != asked) {
      demoBankRefuse(DkCode.dkg30, 'this request id was already used for a different request');
    }
    return (line: lineOf(lineId), done: before != null);
  }

  @override
  Future<BankLineStatus?> matchTillDeposit(
    String lineId, {
    required String sessionId,
    required String requestId,
  }) async {
    final asked = 'match $lineId $sessionId';
    final (:line, :done) = _asked(lineId, requestId, asked);
    if (done) return line.status;
    if (!line.isMoneyIn) demoBankRefuse(DkCode.dkb02, 'money out is no cash brought from the till');
    final left = line.status == BankLineStatus.open && receiptsOf(line).isEmpty ? leftOnLine(line) : 0;
    if (left <= 0 || line.supplierMoney.refunds.isNotEmpty) {
      demoBankRefuse(DkCode.dkb01, 'this movement is not open');
    }
    final sent = tillCash().where((d) => d.sessionId == sessionId).firstOrNull;
    final onItsWay = sent == null ? 0 : _onItsWay(sent);
    if (sent == null || onItsWay <= 0) {
      demoBankRefuse(DkCode.dkb02, 'nothing of this closing of the till is on its way to the bank');
    }
    if (line.currency != tillCurrency()) {
      demoBankRefuse(DkCode.dkb02, 'the till counts in another currency than the movement');
    }
    if (demoBooksClosedOn(line.valueDate, booksClosedThrough)) {
      demoBankRefuse(DkCode.dkb08, 'this movement is dated inside a closed period of the books');
    }
    final cents = onItsWay < left ? onItsWay : left;
    _depositRequests[requestId] = asked;
    return changeLine(
      lineId,
      (l) => l.copyWith(
        status: cents == left ? BankLineStatus.matched : BankLineStatus.open,
        supplierMoney: const BankSupplierMoney(),
        tillMoney: BankTillMoney(
          cards: line.tillMoney.cards,
          deposits: [
            ...line.tillMoney.deposits,
            TillDeposit(
              sessionId: sessionId,
              till: sent.till,
              day: sent.day,
              amountCents: cents,
              matchId: newId('till-deposit'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Future<BankLineStatus?> unmatchTillDeposit(String lineId, {required String reason, required String requestId}) async {
    final asked = 'unmatch $lineId ${reason.trim()}';
    final (:line, :done) = _asked(lineId, requestId, asked);
    if (done) return line.status;
    if (reason.trim().isEmpty) demoBankRefuse(DkCode.dkb02, 'state why the match is undone');
    if (!line.tillMoney.carriesCash) {
      demoBankRefuse(DkCode.dkb01, 'this movement carries no money brought from the till');
    }
    if (demoBooksClosedOn(line.valueDate, booksClosedThrough)) {
      demoBankRefuse(DkCode.dkb06, 'this movement is dated inside a closed period of the books');
    }
    _depositRequests[requestId] = asked;
    return changeLine(
      lineId,
      (l) => l.copyWith(status: BankLineStatus.open, tillMoney: BankTillMoney(cards: l.tillMoney.cards)),
    );
  }
}
