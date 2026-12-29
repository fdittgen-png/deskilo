// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a business that moves connects again on its new server, what the first run there will do, and the payments a provider still
// reported to the old one.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// The part of the business a connection belongs to, in the order the page shows them.
enum ConnectionGroup {
  payments('payments'),
  einvoices('einvoices'),
  tills('tills'),
  badges('badges'),
  publicPage('public_page'),
  accounting('accounting'),
  assistants('assistants'),
  others('others');

  const ConnectionGroup(this.wire);

  /// The word of the server.
  final String wire;
}

/// A connection that does not move by itself.
enum ConnectionKind {
  payments('payments', ConnectionGroup.payments),
  einvoices('einvoices', ConnectionGroup.einvoices),
  tse('tse', ConnectionGroup.tills),
  terminals('terminals', ConnectionGroup.tills),
  boards('boards', ConnectionGroup.tills),
  badges('badges', ConnectionGroup.badges),
  publicPage('public_page', ConnectionGroup.publicPage),
  accounting('accounting', ConnectionGroup.accounting),
  assistants('assistants', ConnectionGroup.assistants),
  calendars('calendars', ConnectionGroup.assistants),
  partners('partners', ConnectionGroup.others),
  invitations('invitations', ConnectionGroup.others);

  const ConnectionKind(this.wire, this.group);

  /// The word of the server.
  final String wire;

  /// Where the page shows it.
  final ConnectionGroup group;

  /// The kind the server calls [wire]; null for one a newer server knows.
  static ConnectionKind? fromWire(String wire) => values.where((k) => k.wire == wire).firstOrNull;
}

/// One connection: how many the business [had], and how many it has [now] on the new server; null where nothing is connected again yet
/// because the business has not moved.
class BusinessConnection {
  const BusinessConnection({required this.kind, required this.had, this.name = '', this.now});

  final ConnectionKind kind;

  /// The provider or the program, as the server writes it; empty where there is only one kind.
  final String name;
  final int had;
  final int? now;

  /// Whether as many are there as before.
  bool get again => (now ?? 0) >= had;
}

/// How many invoices, reminders and recurring entries the jobs make when the business starts.
typedef FirstRun = ({int invoices, int reminders, int entries});

/// What a provider reported late.
enum LateKind { payment, refund, chargeback, payout }

/// A notice that reached the old server after the business had left: the [number] of the payment at its [provider], and the day.
class LatePayment {
  const LatePayment({required this.provider, required this.number, required this.kind, required this.day, required this.byItself});

  final String provider;
  final String number;
  final LateKind kind;
  final DateTime day;

  /// Whether the new server books it; else a person compares.
  final bool byItself;
}

/// The whole answer for the owner.
class BusinessConnections {
  const BusinessConnections({
    required this.arrived,
    required this.connections,
    this.known = true,
    this.atRest = false,
    this.firstRun,
    this.late = const [],
  });

  /// Reads the answer of the server.
  factory BusinessConnections.fromJson(Object? json) {
    const context = 'business_connections_v1';
    final r = JsonReader.of(json, context: context);
    final run = r.objectOrNull('first_run');
    return BusinessConnections(
      arrived: r.boolOr('arrived', fallback: false),
      known: r.boolOr('known', fallback: true),
      atRest: r.boolOr('at_rest', fallback: false),
      connections: [
        for (final one in r.list('connections'))
          if (JsonReader.of(one, context: context) case final c)
            if (ConnectionKind.fromWire(c.string('kind')) case final kind?)
              BusinessConnection(kind: kind, name: c.stringOrNull('name') ?? '', had: c.integer('had'), now: c.intOrNull('now')),
      ],
      firstRun: run == null ? null : (invoices: run.integer('invoices'), reminders: run.integer('reminders'), entries: run.integer('entries')),
      late: [
        for (final one in r.listOrAbsent('late'))
          if (JsonReader.of(one, context: context) case final l)
            if (LateKind.values.asNameMap()[l.string('kind')] case final kind?)
              LatePayment(
                provider: l.string('provider'),
                number: l.string('number'),
                kind: kind,
                day: DateTime.parse(l.string('day')),
                byItself: l.boolOr('by_itself', fallback: false),
              ),
      ],
    );
  }

  /// The same with each number of a payment as [shown] writes it.
  BusinessConnections withNumbers(String Function(String number) shown) => BusinessConnections(
    arrived: arrived,
    connections: connections,
    known: known,
    atRest: atRest,
    firstRun: firstRun,
    late: [
      for (final l in late) LatePayment(provider: l.provider, number: shown(l.number), kind: l.kind, day: l.day, byItself: l.byItself),
    ],
  );

  /// Whether this is the new server.
  final bool arrived;

  /// Whether the copy said what there was.
  final bool known;

  /// Whether nobody can change the business just now.
  final bool atRest;
  final List<BusinessConnection> connections;

  /// What the first run will do; null unless the business is about to start.
  final FirstRun? firstRun;
  final List<LatePayment> late;
}
