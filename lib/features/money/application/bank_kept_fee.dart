// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fee the bank kept of money in, booked before the invoices it is missing for are paid, and taken back when they are
// not. The movement is read before and after, so a fee whose answer got lost is found and never booked again.
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/bank/bank_records.dart';
import '../domain/bank/bank_split_plan.dart';
import 'bank_import_commands.dart';

/// The fee of one movement for as long as its review is open.
class BankKeptFee {
  BankKeptFee({required this.bank, required this.readLine});

  final BankImportCommands bank;

  /// The movement as the server has it now; null when it is not on the statement any more.
  final Future<StoredBankLine?> Function() readLine;

  /// One id per fee and per taking back, until the movement showed that it was done.
  final _ids = <String, String>{};

  /// The fee that was sent and not seen on the movement yet.
  ({int cents, String categoryId, Set<String> before})? _sent;

  /// The server answered that the fee is booked, although the movement could not be read after it.
  bool answered = false;

  /// The last booking ended because the movement is not the one the person saw.
  bool changed = false;

  /// Whether a fee was sent of which nobody knows yet if it stands.
  bool get isUnsettled => _sent != null;

  String _id(String what) => _ids.putIfAbsent(what, newRequestId);

  /// Books [cents] of [seen], the movement as the person has it before them, under [categoryId]. Answers the movement
  /// with the fee on it; null when it was [changed] meanwhile and nothing was booked, or when the fee was found before
  /// the answer came. A refusal propagates.
  Future<StoredBankLine?> book(StoredBankLine seen, {required int cents, required String categoryId}) async {
    changed = false;
    final now = await readLine();
    if (arrivedOn(now)) return now;
    if (now == null || !_isStill(now, seen)) return _changed();
    _sent = (cents: cents, categoryId: categoryId, before: {for (final e in now.booked.entries) e.id});
    try {
      await bank.bookFee(now, feeCents: cents, categoryId: categoryId, requestId: _id('book $cents $categoryId'));
    } on Object catch (e, st) {
      // A second person is asked before anything is written: there is nothing to look for.
      if (bankNeedsSecondPerson(e)) _sent = null;
      Error.throwWithStackTrace(e, st);
    }
    // The review looked after a silence and found it: this answer is late and tells nothing new.
    if (!isUnsettled) return null;
    answered = true;
    final after = await readLine();
    return arrivedOn(after) ? after : _changed();
  }

  /// Whether the fee sent last stands on [now]. From then on it is an entry of the movement like any other.
  bool arrivedOn(StoredBankLine? now) {
    final sent = _sent;
    if (sent == null || now == null) return false;
    final stands = now.booked.entries.any(
      (e) =>
          e.kind == BankEntryKind.fee &&
          !sent.before.contains(e.id) &&
          e.amountCents == sent.cents &&
          e.categoryId == sent.categoryId,
    );
    if (stands) _forget();
    return stands;
  }

  /// Takes [fee] of [line] back for [reason]; the same again is done once. Answers the movement without it, also when
  /// only the answer got lost.
  Future<StoredBankLine?> takeBack(StoredBankLine line, BankLineEntry fee, {required String reason}) async {
    StoredBankLine? after;
    try {
      await bank.unbook(line, fee, reason: reason, requestId: _id('back ${fee.id}'));
    } on Object catch (e, st) {
      after = await _without(fee);
      if (after == null) Error.throwWithStackTrace(e, st);
    }
    after ??= await readLine();
    _forget();
    return after;
  }

  /// The movement when [fee] is gone from it; null while it stands, or when the movement cannot be read either.
  Future<StoredBankLine?> _without(BankLineEntry fee) async {
    try {
      final now = await readLine();
      return now != null && now.booked.entries.every((e) => e.id != fee.id) ? now : null;
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the movement was not read after its fee went back', error: e, stackTrace: st);
      return null;
    }
  }

  /// Whether [now] is as [seen]: the same is free on it, and the same was booked from it.
  bool _isStill(StoredBankLine now, StoredBankLine seen) =>
      now.status == seen.status &&
      BankSplitPlan.of(now).freeCents == BankSplitPlan.of(seen).freeCents &&
      now.booked.takenCents == seen.booked.takenCents;

  /// Ends the booking: the movement is another one now.
  StoredBankLine? _changed() {
    _forget();
    changed = true;
    return null;
  }

  /// Nothing is under way any more: the next fee is a request of its own.
  void _forget() {
    _sent = null;
    answered = false;
    _ids.clear();
  }
}
