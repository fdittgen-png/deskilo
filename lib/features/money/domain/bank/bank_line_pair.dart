// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5285 -- the two lines of a transfer between the business's own accounts: a
// debit of one account and a credit of another, of one amount and currency,
// whose value days are within the matching window. The server proposes the
// lines that fit (bank_statement_lines_v1 'pair_candidates', the bank's
// transfers first), for the person who may decide both sides; paired, both
// are set aside as a transfer between own accounts and name each other.
// Nothing is booked. Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import 'bank_label_kinds.dart';

/// A line of another account of the business: the other side a line is paired
/// with, or one that could be.
@immutable
class BankPairLine {
  const BankPairLine({
    required this.id,
    required this.statementId,
    required this.valueDate,
    required this.amountCents,
    required this.account,
    this.counterpartyName = '',
    this.kind,
  });

  factory BankPairLine.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'bank pair');
    final day = r.dateTime('value_date');
    return BankPairLine(
      id: r.string('id'),
      statementId: r.stringOr('statement_id'),
      valueDate: DateTime.utc(day.year, day.month, day.day),
      amountCents: r.integer('amount_cents'),
      account: r.stringOr('account'),
      counterpartyName: r.stringOr('counterparty_name'),
      kind: BankLineKind.values.asNameMap()[r.stringOrNull('kind')],
    );
  }

  /// The line (bank_statement_lines.id) and its statement.
  final String id;
  final String statementId;
  final DateTime valueDate;

  /// Minor units, of the opposite sign of the line it is paired with.
  final int amountCents;

  /// The name of its bank account (the account's name, else the statement's).
  final String account;
  final String counterpartyName;

  /// What the bank's label named it; null when it named nothing this build knows.
  final BankLineKind? kind;
}

/// Whether [line] of [amountCents] on [valueDate] and [other] are the two sides
/// of one transfer: one leaves, the other arrives, for the same amount, within
/// [windowDays] of each other. The server checks it again, with the accounts.
bool bankLinesPair({
  required int amountCents,
  required DateTime valueDate,
  required BankPairLine other,
  required int windowDays,
}) =>
    amountCents != 0 &&
    other.amountCents == -amountCents &&
    other.valueDate.difference(valueDate).inDays.abs() <= windowDays;
