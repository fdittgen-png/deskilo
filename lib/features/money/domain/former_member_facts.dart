// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What decides whether a member who leaves is proposed as a customer, and whether somebody who left can still be one.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/data/enum_wire.dart';

/// The billing record the business keeps of a person.
enum FormerMemberRecord {
  /// There is none.
  none,

  /// There is one in use: whoever left with it is a customer.
  live,

  /// There is one, put aside.
  archived,

  /// A state this version of the app does not know: nothing is asked and nothing is sent.
  unknown,
}

/// What the server knows of a member who leaves, or who left, before "Still a customer?" is asked.
class FormerMemberFacts {
  const FormerMemberFacts({
    required this.record,
    required this.revision,
    required this.possible,
    this.leftOn,
    this.openInvoice = false,
    this.runningOrder = false,
  });

  /// Reads one answer of the server.
  factory FormerMemberFacts.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'former_member_customer_facts');
    return FormerMemberFacts(
      record: enumOr(FormerMemberRecord.values, r.string('state'), FormerMemberRecord.unknown, area: 'money'),
      revision: r.integer('revision'),
      possible: r.isTrue('possible'),
      // a day without a time: read as it is written, in no zone
      leftOn: DateTime.tryParse(r.stringOrNull('left_on') ?? ''),
      openInvoice: r.isTrue('open_invoice'),
      runningOrder: r.isTrue('running_order'),
    );
  }

  final FormerMemberRecord record;

  /// The revision of the billing record that was read; 0 where there is none.
  final int revision;

  /// Whether this person can be kept as a customer at all.
  final bool possible;

  /// The day the membership ended; null while it runs, or when it is not known.
  final DateTime? leftOn;

  /// An invoice of theirs is not paid yet.
  final bool openInvoice;

  /// An order of theirs is confirmed and not finished.
  final bool runningOrder;

  /// Whether to propose that they stay a customer: something between them and the business is still open.
  bool get proposed => openInvoice || runningOrder;

  /// Whether the question is open: they can be a customer, and are none by themselves.
  bool get asks => possible && (record == FormerMemberRecord.none || record == FormerMemberRecord.archived);
}
