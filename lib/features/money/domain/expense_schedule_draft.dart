// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;

import 'expense_schedule.dart';

/// What a person's own recurring expense says: what for, how much, from when, how often and how long.
class ExpenseScheduleDraft {
  ExpenseScheduleDraft({
    required String title,
    required this.amountCents,
    required this.startsOn,
    required this.unit,
    this.every = 1,
    this.repeatCount,
    this.endsOn,
    this.description = '',
  }) : title = title.trim();

  /// Without the blanks around it.
  final String title;

  /// Null: no amount could be read from what was typed.
  final int? amountCents;
  final DateTime startsOn;
  final ScheduleUnit unit;
  final int every;
  final int? repeatCount;
  final DateTime? endsOn;
  final String description;

  /// The last day as the server takes it; null: it has none.
  String? get lastDay => switch (endsOn) {
    final day? => isoDay(day),
    null => null,
  };

  /// All of it, written out: two drafts with the same content are the same request to the server.
  String get content => jsonEncode([
    title,
    amountCents,
    isoDay(startsOn),
    unit.name,
    every,
    repeatCount,
    lastDay,
    description,
  ]);
}
