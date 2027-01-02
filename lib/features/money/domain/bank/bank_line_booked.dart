// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What was booked from a movement of the bank without a bill or an invoice
// (`bank_line_entries`), why an open movement waits ("to clarify"), and what an
// equal movement ended as last time (`bank_line_last_time_v1`). Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import 'bank_line_targets.dart';

/// What an entry of a movement is: a cost of money out, an income of money in,
/// the fee the bank kept before it paid money in out, or the owner's own money
/// ([own]), put in with money in and taken out with money out.
enum BankEntryKind {
  cost,
  income,
  fee,
  own;

  /// The kind [wire] names; null for one this build does not know.
  static BankEntryKind? fromWire(String? wire) => values.asNameMap()[wire];
}

/// One entry booked from a movement.
@immutable
class BankLineEntry {
  const BankLineEntry({
    required this.id,
    required this.kind,
    required this.amountCents,
    required this.day,
    this.categoryId,
    this.categoryCode = '',
    this.category = '',
    this.vatPercent,
    this.taxCents = 0,
    this.note = '',
    this.by = '',
  });

  /// A member of `entries`; null for a kind this build does not know.
  static BankLineEntry? fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'bank entry');
    final kind = BankEntryKind.fromWire(r.stringOrNull('kind'));
    if (kind == null) return null;
    return BankLineEntry(
      id: r.string('id'),
      kind: kind,
      amountCents: r.integer('amount_cents'),
      day: _day(r, 'day'),
      categoryId: r.stringOrNull('category_id'),
      categoryCode: r.stringOr('category_code'),
      category: r.stringOr('category'),
      vatPercent: (r.raw('vat_percent') as num?)?.toDouble(),
      taxCents: r.intOrNull('tax_cents') ?? 0,
      note: r.stringOr('note'),
      by: r.stringOr('by'),
    );
  }

  final String id;
  final BankEntryKind kind;

  /// What was booked, always more than nothing.
  final int amountCents;
  final DateTime day;

  /// The category of a cost or a fee: its id, its code and its name as it was.
  final String? categoryId;
  final String categoryCode;
  final String category;

  /// The rate the entry was booked with, null without VAT, and its tax.
  final double? vatPercent;
  final int taxCents;
  final String note;

  /// The name of who booked it, empty when it is not known.
  final String by;
}

/// The account of the books own money of a movement goes to; [asked] is false
/// where the business keeps no books here and none is needed.
@immutable
class BankOwnAccount {
  const BankOwnAccount({required this.asked, this.code = '', this.name = ''});

  /// The answer of `own_money_account_v1`.
  factory BankOwnAccount.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'own money account');
    return BankOwnAccount(asked: r.raw('asked') == true, code: r.stringOr('code'), name: r.stringOr('name'));
  }

  final bool asked;

  /// Its number and name; empty while nobody chose one.
  final String code;
  final String name;

  /// The books need an account for it and have none.
  bool get isMissing => asked && code.isEmpty;
}

/// Why an open movement waits: the note, its day and who wrote it.
@immutable
class BankToClarify {
  const BankToClarify({required this.day, this.note = '', this.by = ''});

  /// The member `to_clarify` of a movement.
  factory BankToClarify.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'bank to clarify');
    return BankToClarify(day: _day(r, 'day'), note: r.stringOr('note'), by: r.stringOr('by'));
  }

  final String note;
  final DateTime day;
  final String by;
}

/// What a movement carries of its own, beside payments and bills.
@immutable
class BankLineBooked {
  const BankLineBooked({this.entries = const [], this.toClarify, this.recordedBy = ''});

  /// The members of a row of `bank_statement_lines_v1`; nothing from a server that tells none.
  factory BankLineBooked.fromJson(JsonReader r) => BankLineBooked(
    entries: [for (final e in r.list('entries')) ?BankLineEntry.fromJson(e)],
    toClarify: switch (r.raw('to_clarify')) {
      null => null,
      final c => BankToClarify.fromJson(c),
    },
    recordedBy: r.stringOr('recorded_by_name'),
  );

  /// The costs, the fee and the income that stand, in the order they were booked.
  final List<BankLineEntry> entries;

  /// Set while the movement is open and waits for an answer.
  final BankToClarify? toClarify;

  /// Who of the business recorded the payment of the movement; empty for one the customer declared, and when nobody may be
  /// named.
  final String recordedBy;

  /// This with the payment recorded by [name].
  BankLineBooked recordedAs(String name) => BankLineBooked(entries: entries, toClarify: toClarify, recordedBy: name);

  /// What the entries take of the movement; the fee the bank kept gives its
  /// amount, for the customers paid that much more than arrived.
  int get takenCents =>
      entries.fold(0, (sum, e) => sum + (e.kind == BankEntryKind.fee ? -e.amountCents : e.amountCents));

  /// What the bank kept of money in.
  int get feeCents =>
      entries.fold(0, (sum, e) => sum + (e.kind == BankEntryKind.fee ? e.amountCents : 0));

  /// What of the movement is the owner's own money.
  int get ownMoneyCents =>
      entries.fold(0, (sum, e) => sum + (e.kind == BankEntryKind.own ? e.amountCents : 0));

  /// This with [entry] too.
  BankLineBooked plus(BankLineEntry entry) =>
      BankLineBooked(entries: [...entries, entry], toClarify: toClarify, recordedBy: recordedBy);

  /// This without the entry [id].
  BankLineBooked without(String id) => BankLineBooked(
    entries: [for (final e in entries) if (e.id != id) e],
    toClarify: toClarify,
    recordedBy: recordedBy,
  );

  /// This without the notes and names a person typed: what a recording may show of it.
  BankLineBooked get withoutWords => BankLineBooked(
    entries: [
      for (final e in entries)
        BankLineEntry(
          id: e.id,
          kind: e.kind,
          amountCents: e.amountCents,
          day: e.day,
          categoryId: e.categoryId,
          categoryCode: e.categoryCode,
          category: e.category,
          vatPercent: e.vatPercent,
          taxCents: e.taxCents,
        ),
    ],
    toClarify: toClarify == null ? null : BankToClarify(day: toClarify!.day),
  );

  /// These entries with the reason to wait [note], or none.
  BankLineBooked waitingFor(BankToClarify? note) =>
      BankLineBooked(entries: entries, toClarify: note, recordedBy: recordedBy);
}

/// Why an earlier movement is equal: the same account of the other side, or the same text.
enum BankLastReason { iban, text }

/// What an equal movement ended as last time: a cost, an income, own money, or set aside.
@immutable
class BankLastTime {
  const BankLastTime({
    required this.lineId,
    required this.reason,
    required this.day,
    this.kind,
    this.setAside,
    this.categoryId,
    this.categoryCode = '',
    this.category = '',
  });

  /// A row of `bank_line_last_time_v1`; null for an end this build does not know.
  static BankLastTime? fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'bank last time');
    final ended = r.stringOrNull('ended_as');
    final kind = BankEntryKind.fromWire(ended);
    final aside = ended != 'set_aside'
        ? null
        : BankSetAsideKind.values.where((k) => k.wire == r.stringOrNull('set_aside_kind')).firstOrNull;
    if (kind == null && aside == null) return null;
    return BankLastTime(
      lineId: r.string('line_id'),
      reason: r.stringOrNull('reason') == 'iban' ? BankLastReason.iban : BankLastReason.text,
      day: _day(r, 'day'),
      kind: kind,
      setAside: aside,
      categoryId: r.stringOrNull('category_id'),
      categoryCode: r.stringOr('category_code'),
      category: r.stringOr('category'),
    );
  }

  /// The open movement this is proposed for.
  final String lineId;
  final BankLastReason reason;

  /// The value day of the earlier movement.
  final DateTime day;

  /// What was booked, or null when it was set aside as [setAside].
  final BankEntryKind? kind;
  final BankSetAsideKind? setAside;

  /// The category of a cost; without an id it was retired since.
  final String? categoryId;
  final String categoryCode;
  final String category;

  /// The category of the cost was retired since: it is named, and another one is chosen.
  bool get isRetired => kind == BankEntryKind.cost && categoryId == null;

  /// Whether one press may do the same again: a cost whose category is still in use, an income, own money, or a kind of
  /// set aside a person still chooses and that says enough without a note.
  bool get canRepeat => switch (kind) {
    BankEntryKind.cost => categoryId != null,
    BankEntryKind.income || BankEntryKind.own => true,
    BankEntryKind.fee => false,
    null => switch (setAside) {
      BankSetAsideKind.private || BankSetAsideKind.ownTransfer || BankSetAsideKind.tax => true,
      _ => false,
    },
  };
}

/// The words of [text] two movements are compared by: its letters alone, without digits, dates and signs; empty when
/// fewer than four letters are left (`bank_line_text_key`).
String bankTextKey(String text) {
  final key = text.toLowerCase().replaceAll(RegExp(r'[^\p{L}]+', unicode: true), ' ').trim();
  return key.replaceAll(' ', '').length >= 4 ? key : '';
}

/// A calendar day of the wire at UTC midnight.
DateTime _day(JsonReader r, String key) {
  final d = r.dateTime(key);
  return DateTime.utc(d.year, d.month, d.day);
}
