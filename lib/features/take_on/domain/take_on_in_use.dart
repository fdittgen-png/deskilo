// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What keeps a file from being taken back: the records of it something else in the business needs.
import 'take_on_batch.dart';

/// What uses a record a file made.
enum TakeOnUse {
  /// An invoice, or a draft of one.
  invoice,

  /// A quote.
  quote,

  /// An order of a customer.
  order,

  /// A project.
  project,

  /// Goods that moved, or a count of them.
  stock,

  /// A purchase document.
  purchase,

  /// A payment.
  payment,

  /// A booking.
  booking,

  /// Anything else the server names no closer.
  other,

  /// A use this build does not know. A person reads the same of it as of another use.
  unknown,
}

/// One record of a file that is in use.
class TakeOnUsedRecord {
  /// The record [recordId] of the line [line], with what uses it.
  const TakeOnUsedRecord({required this.line, required this.key, required this.recordId, required this.usedBy});

  /// The row in the person's own table.
  final int line;

  /// The key of the line, as it is kept.
  final String key;

  /// The id of the record.
  final String recordId;

  /// What uses it, each once.
  final Set<TakeOnUse> usedBy;
}

/// The records that are in the way of taking a file back.
class TakeOnInUse {
  /// All [count] of them, with the first ones in [records].
  const TakeOnInUse({required this.count, required this.records});

  /// The most records that are named.
  static const most = 200;

  /// How many are in use, also the ones that are not named.
  final int count;

  /// The first ones in the order of the table, at most [most].
  final List<TakeOnUsedRecord> records;
}

/// The answer to taking the next lines back: where the file stands, and what is in the way, or null when nothing is.
typedef TakeOnTakenBack = ({TakeOnStanding standing, TakeOnInUse? inUse});
