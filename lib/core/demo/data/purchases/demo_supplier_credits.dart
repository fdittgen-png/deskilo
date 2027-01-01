// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A supplier's credit note in the Demo, as the server applies it: up to what remains it settles the bill it names, the
// supplier owes the rest, and that settles a later bill. What is left of it is always worked out from its uses.
import 'dart:math' show max, min;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;

import '../../../codes/dk_code.dart';
import '../book_profile_repository.dart' show demoDayOf;
import 'demo_purchase_book.dart';
import 'demo_purchase_rules.dart';
import 'demo_purchase_tax.dart';
import 'demo_purchase_variance.dart';
import 'demo_purchases_domain.dart';

/// What the applied credit note [note] did, as the server's `purchase_credit_note_json` says it; null for a note not
/// applied and for any other document.
SupplierCredit? demoCreditOf(DemoPurchaseBook b, PurchaseDetail note) {
  final s = note.summary;
  if (s.kind != PurchaseKind.creditNote || s.state != PurchaseState.approved) return null;
  final owed = b.owedCredits.where((c) => c.noteId == s.id).firstOrNull;
  final settled = [
    for (final r in b.payables)
      for (final a in r.obligation.allocations) (row: r, part: a),
  ];
  final uses = [
    for (final (:row, :part) in settled)
      if (owed != null && part.supplierCreditId == owed.id && !part.isReversal && !part.reversed)
        SupplierCreditUse(
          allocationId: part.id,
          obligationId: row.obligation.id,
          purchaseId: row.purchase.id,
          reference: row.purchase.reference,
          amountCents: part.amountCents,
          usedOn: part.paidOn,
        ),
  ];
  return SupplierCredit(
    purchaseId: s.id,
    reference: s.reference,
    billId: note.originalDocumentId,
    currency: s.currency.isEmpty ? b.functionalCurrency : s.currency,
    appliedCents: settled
        .where((e) => e.part.id == demoCreditAllocationId(s.id))
        .fold(0, (sum, e) => sum + e.part.amountCents),
    creditId: owed?.id,
    owedCents: owed?.amountCents ?? 0,
    // used by a bill or paid back by the bank, never both
    leftCents: b.refunds
        .where((r) => r.creditId == owed?.id)
        .fold(uses.fold(owed?.amountCents ?? 0, (left, u) => left - u.amountCents), (left, r) => left - r.amountCents),
    uses: uses,
    supplierId: s.supplierId,
    supplierName: note.supplierName,
  );
}

/// The payable [o] as it is read: with the credit notes applied to its bill, or [o] itself when there are none.
PurchaseObligation demoAsRead(DemoPurchaseBook b, PurchaseObligation o) {
  final notes = [
    if (o.creditorKind == CreditorKind.supplier)
      for (final n in demoNotesOf(b, o.purchaseId))
        // nobody gave a withdrawal: the payable names it by itself
        if (n.summary.isCreditNote) ?demoCreditOf(b, n),
  ];
  return notes.isEmpty ? o : demoWithNotes(o, notes);
}

/// Applies the notes and uses what the suppliers owe. The checks stand in the order of the server's functions
/// `apply_supplier_credit_note_v1` and `use_supplier_credit_v1`, with their codes and details.
class DemoSupplierCredits {
  DemoSupplierCredits(this._b);

  final DemoPurchaseVariance _b;

  String _currency(String currency) => currency.isEmpty ? _b.functionalCurrency : currency;

  /// The draft credit note [purchaseId] at [revision], refused when it is anything else. Asked before the rule on one's
  /// own decisions, as on the server.
  PurchaseDetail draftNote(String purchaseId, int revision) {
    final i = _b.doc(purchaseId);
    if (i < 0) throw demoFieldRefused('purchase', 'unknown', 'unknown purchase');
    final d = _b.held[i];
    if (d.summary.kind != PurchaseKind.creditNote) {
      throw demoFieldRefused('kind', 'not_a_credit_note', 'only a credit note is applied to a bill');
    }
    if (d.summary.state != PurchaseState.draft) {
      throw demoRefused(DkCode.dkd01, 'this credit note is already decided');
    }
    if (d.revision != revision) throw demoRefused(DkCode.dk409, 'stale revision', {'revision': d.revision});
    return d;
  }

  /// The index of the payable of the bill that [note] names, refused when the two do not belong together.
  int _payableOf(PurchaseDetail note) {
    final billId = note.originalDocumentId;
    if (billId == null) {
      throw demoFieldRefused('original_document_id', 'missing', 'name the bill this credit note reverses');
    }
    final supplier = note.summary.supplierId;
    if (supplier == null) throw demoFieldRefused('supplier_id', 'missing', 'a credit note needs its supplier');
    final at = _b.doc(billId);
    final bill = at < 0 ? null : _b.held[at].summary;
    if (bill == null || bill.kind != PurchaseKind.bill || bill.state != PurchaseState.approved) {
      throw demoRefused(DkCode.dkd01, 'the bill must be approved first');
    }
    final p = _b.supplierRow(billId);
    final o = p < 0 ? null : _b.payables[p].obligation;
    // a bill handed over approved may name its supplier on the payable only
    if ((bill.supplierId ?? o?.creditorId) != supplier) {
      throw demoFieldRefused('supplier_id', 'not_the_bills', 'the credit note and its bill have the same supplier');
    }
    if (_currency(bill.currency) != _currency(note.summary.currency)) {
      throw demoFieldRefused('currency', 'not_the_bills', 'the credit note is in the currency of its bill');
    }
    if (o == null) throw demoFieldRefused('original_document_id', 'no_payable', 'the bill has no payable');
    if (o.state == ObligationState.cancelled) {
      throw demoRefused(DkCode.dkd01, 'this payable is not open', {'state': o.state.name});
    }
    return p;
  }

  /// The applied note [purchaseId] at [revision], refused when it is anything else. Asked before the rule on one's own
  /// decisions, as on the server.
  PurchaseDetail appliedNote(String purchaseId, int revision) {
    final i = _b.doc(purchaseId);
    if (i < 0) throw demoFieldRefused('purchase', 'unknown', 'unknown purchase');
    final d = _b.held[i];
    if (d.summary.kind != PurchaseKind.creditNote) {
      throw demoFieldRefused('kind', 'not_a_credit_note', 'only a credit note is taken back');
    }
    // the withdrawal of a bill that an invoice replaced stands with that invoice
    if (d.summary.state != PurchaseState.approved || d.summary.withdrawal != null) {
      throw demoRefused(DkCode.dkd01, 'this credit note is not applied');
    }
    if (d.revision != revision) throw demoRefused(DkCode.dk409, 'stale revision', {'revision': d.revision});
    return d;
  }

  /// Takes the applied [note] back for [reason]: its bill owes the amount again and waits for its goods again where the note
  /// had ended that, and the supplier owes nothing from it. A bill that a person released stays released.
  PurchaseState takeBack(PurchaseDetail note, String reason, String requestId) {
    if (note.bookedOn case final day? when _b.booksClosedOn?.call(day) ?? false) {
      throw demoRefused(DkCode.dkb08, 'the day of the credit note lies in a closed period', {
        'day': isoDay(day),
        'what': 'credit_note',
      });
    }
    final credit = demoCreditOf(_b, note)!;
    if (credit.leftCents != credit.owedCents) {
      throw demoFieldRefused('credit', 'used', 'a part of what the supplier owes from it was used or paid back');
    }
    final id = note.summary.id;
    _b.held[_b.doc(id)] = demoInState(note, PurchaseState.cancelled);
    _b.owedCredits.removeWhere((c) => c.noteId == id);
    final p = _b.supplierRow(note.originalDocumentId!);
    final o = _b.payables[p].obligation;
    final settled = o.allocations.where((a) => a.id == demoCreditAllocationId(id) && !a.reversed).firstOrNull;
    _b.store(
      p,
      demoRestate(
        o,
        paid: o.paidCents - (settled?.amountCents ?? 0),
        allocations: settled == null ? o.allocations : demoReversed(o, settled, reason),
      ),
    );
    if (o.state == ObligationState.open && o.hold.reason == ObligationHold.variance && o.hold.releaseReason.isEmpty) {
      _b.holdOnVariance(o.purchaseId);
    }
    _b.requests[requestId] = id;
    return PurchaseState.cancelled;
  }

  /// Refuses [note] where it takes more off some goods than its bill [billId] and the notes before it left of them, for a
  /// credit of their price and for every credit once their price was credited: goods are told by their item, or by their words
  /// where they have none.
  void _refuseAboveLine(PurchaseDetail note, String billId) {
    String words(PurchaseLine l) => l.description.trim().toLowerCase();
    bool alike(PurchaseLine a, PurchaseLine b) =>
        a.serviceId == b.serviceId && (b.serviceId != null || words(a) == words(b));
    int of(PurchaseDetail d, PurchaseLine goods) =>
        d.lines.where((l) => alike(l, goods)).fold(0, (sum, l) => sum + l.grossCents);
    final bill = _b.held[_b.doc(billId)];
    final before = demoNotesOf(_b, billId);
    bool repriced(PurchaseLine l) => before.any((n) => n.lines.any((x) => x.priceOnly && alike(x, l)));
    for (final l in note.lines.where((l) => l.priceOnly || repriced(l))) {
      final left = before.fold(of(bill, l), (rest, n) => rest - of(n, l));
      if (of(note, l) > left) {
        throw demoFieldRefused('lines', 'too_much', 'the credit is larger than what is left of the line it corrects', {
          'left_cents': max(left, 0),
        });
      }
    }
  }

  /// Applies the draft note [purchaseId]: what remains of its bill is settled, the supplier owes the rest, and a hold
  /// for a variance ends when the bill less its notes agrees with the accepted goods.
  PurchaseState apply(String purchaseId, int revision, String requestId) {
    final note = draftNote(purchaseId, revision);
    final p = _payableOf(note);
    final o = _b.payables[p].obligation;
    final cents = note.grossCents;
    if (cents <= 0) throw demoFieldRefused('lines', 'missing', 'a credit note needs an amount');
    demoRefuseTaxOffRate(note);
    final left = demoNotesOf(_b, o.purchaseId).fold(o.amountCents, (rest, n) => rest - n.grossCents);
    if (cents > left) {
      throw demoFieldRefused(
        'lines',
        'too_much',
        'the credit note is larger than its bill, with the notes before it',
        {'left_cents': left},
      );
    }
    _refuseAboveLine(note, o.purchaseId);
    final settles = min(cents, max(o.remainingCents, 0));
    final today = demoDayOf(_b.clock());
    final applied = demoInState(note, PurchaseState.approved);
    _b.held[_b.doc(purchaseId)] = applied;
    _b.approvedOn[purchaseId] = today;
    if (cents > settles) {
      _b.owedCredits.add((id: 'demo-owed-$purchaseId', noteId: purchaseId, amountCents: cents - settles, day: today));
    }
    final ended = _settleBill(p, o, applied, settles, today);
    _b.requests[requestId] = purchaseId;
    if (ended) {
      _b.onHoldEnded?.call(_b.actor(), {
        'purchase_id': o.purchaseId,
        'reference': _b.payables[p].purchase.reference,
        'credit_id': purchaseId,
        'credit_reference': note.summary.reference,
        'amount_cents': cents,
        'currency': _currency(note.summary.currency),
      });
    }
    return PurchaseState.approved;
  }

  /// Settles [cents] of the payable [o], held at [p], by [note] and compares a bill held for a variance again; answers
  /// whether its hold ended. The note already counts as applied, so the comparison sees it.
  bool _settleBill(int p, PurchaseObligation o, PurchaseDetail note, int cents, DateTime day) {
    final compared = o.releasable ? _b.varianceOf(o.purchaseId) : null;
    final ended = compared?.agrees ?? false;
    _b.store(
      p,
      demoRestate(
        o,
        paid: o.paidCents + cents,
        allocations: [
          ...o.allocations,
          if (cents > 0)
            SettlementAllocation(
              id: demoCreditAllocationId(note.summary.id),
              isReversal: false,
              isCredit: true,
              amountCents: cents,
              method: 'credit',
              reference: note.summary.reference,
              paidOn: day,
            ),
        ],
        state: ended ? ObligationState.open : null,
        hold: compared == null
            ? null
            : ObligationHold(reason: o.hold.reason, expectedCents: compared.expectedCents),
      ),
    );
    return ended;
  }

  /// The payable [command] settles, refused when the credit or the payable cannot be used together. Asked before the
  /// rule on who pays a bill they approved, as on the server.
  PurchaseObligation usablePayable(SupplierCreditCommand command) {
    final credit = _owed(command.creditId);
    if (credit == null) throw demoFieldRefused('credit', 'unknown', 'unknown supplier credit');
    final i = _b.row(command.obligationId);
    if (i < 0) throw demoFieldRefused('obligation', 'unknown', 'unknown obligation');
    final o = _b.payables[i].obligation;
    if (o.creditorKind != CreditorKind.supplier || o.creditorId != credit.supplierId) {
      throw demoFieldRefused('obligation', 'another_supplier', 'the credit is used for a bill of the same supplier');
    }
    if (_currency(o.currency) != credit.currency) {
      throw demoFieldRefused('currency', 'not_the_credits', 'the credit is used for a bill in its currency');
    }
    if (o.state == ObligationState.held) {
      throw demoRefused(
        DkCode.dkx10,
        'this payable is held until a person who approves expenses releases it',
        {'obligation_id': o.id, 'hold_reason': o.hold.reason},
      );
    }
    if (o.state != ObligationState.open) {
      throw demoRefused(DkCode.dkd01, 'this payable is not open', {'state': o.state.name});
    }
    return o;
  }

  /// What the supplier owes as [creditId], or null.
  SupplierCredit? _owed(String creditId) => list().where((c) => c.creditId == creditId).firstOrNull;

  /// Settles the part of a later bill that [command] names with what the supplier owes.
  PurchaseObligation use(SupplierCreditCommand command) {
    final o = usablePayable(command);
    final credit = _owed(command.creditId)!;
    final cents = command.amountCents;
    if (o.revision != command.revision) throw demoRefused(DkCode.dk409, 'stale revision', {'revision': o.revision});
    if (cents <= 0) throw demoFieldRefused('amount', 'not_positive', 'the amount must be positive');
    if (cents > credit.leftCents) {
      throw demoFieldRefused('amount', 'above_credit', 'the amount exceeds what is left of the credit', {
        'left_cents': credit.leftCents,
      });
    }
    if (cents > o.remainingCents) {
      throw demoFieldRefused('amount', 'above_remaining', 'the amount exceeds what remains of the payable', {
        'remaining_cents': o.remainingCents,
      });
    }
    final next = demoRestate(
      o,
      paid: o.paidCents + cents,
      allocations: [
        ...o.allocations,
        SettlementAllocation(
          id: 'demo-credit-use-${o.id}-${o.allocations.length + 1}',
          isReversal: false,
          isCredit: true,
          amountCents: cents,
          method: 'credit',
          reference: credit.reference,
          paidOn: demoDayOf(_b.clock()),
          supplierCreditId: command.creditId,
        ),
      ],
    );
    _b.store(_b.row(o.id), next);
    return _b.settled[command.requestId] = next;
  }

  /// What notes settle of [o] and can become a debt of the supplier again, the newest first: not a note of which the supplier
  /// owes a part already, and not the withdrawal of a bill that an invoice replaced.
  List<SettlementAllocation> givable(PurchaseObligation o) => [
    for (final a in o.allocations.reversed)
      if (a.isCredit && !a.isReversal && !a.reversed && (a.supplierCreditId != null || _freshNoteOf(a) != null)) a,
  ];

  /// The id of the applied note that made the settlement [a] and owes nothing beside it, or null.
  String? _freshNoteOf(SettlementAllocation a) => [
    for (final d in _b.held)
      if (demoCreditAllocationId(d.summary.id) == a.id &&
          d.summary.withdrawal == null &&
          !_b.owedCredits.any((c) => c.noteId == d.summary.id))
        d.summary.id,
  ].firstOrNull;

  /// Gives [cents] of the notes on the open payable [obligationId] at [revision] back, the newest first: the supplier owes them
  /// and the payable remains due for as much. Then it is paid with [pay]; once that is refused nothing was given back.
  Future<T> givingBack<T>(String obligationId, int revision, int cents, Future<T> Function() pay) async {
    final at = _b.row(obligationId);
    final o = at < 0 ? null : _b.payables[at].obligation;
    if (o == null || o.state != ObligationState.open) throw demoRefused(DkCode.dkd01, 'this payable is not open');
    if (o.revision != revision) throw demoRefused(DkCode.dk409, 'stale revision', {'revision': o.revision});
    var (now, over) = (o, cents);
    final owing = <String>{};
    for (final a in givable(o)) {
      if (over <= 0) break;
      final back = min(over, a.amountCents);
      over -= back;
      final note = a.supplierCreditId == null ? _freshNoteOf(a) : null;
      SettlementAllocation part(String id, int amount, {bool reversed = false}) => SettlementAllocation(
        id: id,
        isReversal: false,
        isCredit: true,
        amountCents: amount,
        method: a.method,
        reference: a.reference,
        paidOn: a.paidOn,
        reversed: reversed,
        supplierCreditId: a.supplierCreditId,
      );
      final gone = part('${a.id}-back-${now.allocations.length}', a.amountCents, reversed: true);
      now = demoRestate(
        now,
        paid: now.paidCents - back,
        allocations: [
          for (final x in demoReversed(now, a, '')) if (x.id == a.id) gone else x,
          if (a.amountCents > back) part(a.id, a.amountCents - back),
        ],
      );
      if (note != null) {
        owing.add(note);
        _b.owedCredits.add((id: 'demo-owed-$note', noteId: note, amountCents: back, day: demoDayOf(_b.clock())));
      }
    }
    _b.store(at, now);
    try {
      return await pay();
    } on Object {
      _b.store(_b.row(obligationId), o);
      _b.owedCredits.removeWhere((c) => owing.contains(c.noteId));
      rethrow;
    }
  }

  /// What the suppliers owe: what is not used up first, the newest first.
  List<SupplierCredit> list() {
    final all = [
      for (final c in _b.owedCredits.reversed) ?demoCreditOf(_b, _b.held[_b.doc(c.noteId)]),
    ];
    return [...all.where((c) => c.leftCents != 0), ...all.where((c) => c.leftCents == 0)];
  }
}
