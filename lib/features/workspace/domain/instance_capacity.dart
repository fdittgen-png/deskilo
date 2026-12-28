// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How full a server is, as its operator reads it (`instance_capacity_v1`): numbers and the names of tables, nothing of a
// business.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// One table of the database and how much room it takes, its indexes counted in.
typedef TableSize = ({String name, int bytes});

/// The figures of the server and the two things its operator decides: how many businesses it takes, and whether new ones.
class InstanceCapacity {
  const InstanceCapacity({
    required this.businesses,
    required this.limit,
    required this.limitMin,
    required this.limitMax,
    required this.takesNew,
    required this.databaseBytes,
    required this.people,
    required this.tables,
  });

  /// The server's answer; a figure that is missing is an error, never a zero.
  factory InstanceCapacity.fromJson(Object? json) {
    const context = 'instance_capacity_v1';
    final r = JsonReader.of(json, context: context);
    return InstanceCapacity(
      businesses: r.integer('businesses'),
      limit: r.integer('limit'),
      limitMin: r.integer('limit_min'),
      limitMax: r.integer('limit_max'),
      takesNew: r.string('new_businesses') == 'open',
      databaseBytes: r.integer('database_bytes'),
      people: r.integer('people'),
      tables: [
        for (final t in r.requiredList('tables'))
          if (JsonReader.of(t, context: '$context.tables') case final row)
            (name: row.string('name'), bytes: row.integer('bytes')),
      ],
    );
  }

  /// How many businesses there are; a business and its test copy count as one.
  final int businesses;

  /// How many the server takes. It may be below [businesses]: then only new ones are stopped.
  final int limit;

  /// The smallest and the largest number the server accepts as its [limit].
  final int limitMin, limitMax;

  /// Whether the operator lets new businesses in, whatever room there is.
  final bool takesNew;

  final int databaseBytes;

  /// The people who have an account on the server.
  final int people;

  /// The largest tables, the largest first.
  final List<TableSize> tables;

  /// Whether there is no place left.
  bool get isFull => businesses >= limit;

  /// The part of the places that is taken, from 0 to 1.
  double get share => isFull ? 1 : businesses / limit;

  /// The number of businesses typed as [text], or null when it is none the server accepts.
  int? limitTyped(String text) {
    final typed = int.tryParse(text.trim());
    return typed == null || typed < limitMin || typed > limitMax ? null : typed;
  }
}
