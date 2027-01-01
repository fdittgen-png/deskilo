// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a visitor reads in the lists of the Demo stands there once: no two documents of a business share a number, and no
// customer is written twice. What already happened there happened by the Demo's own day, whatever the clock of the machine
// says.
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/devices/connected_boards_provider.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_visit.dart';

/// Those of [values] that stand more than once.
Set<String> _twice(Iterable<String> values) {
  final seen = <String>{};
  return {
    for (final v in values)
      if (v.isNotEmpty && !seen.add(v)) v,
  };
}

/// How a name or an address reads to a person: without case and without spaces around it.
String _read(String words) => words.trim().toLowerCase();

void main() {
  late DemoVisit visit;
  late ProviderContainer look;

  setUp(() async {
    visit = DemoVisit();
    look = await visit.lookAs(DemoPersona.owner);
  });

  test(
    'in every business a number stands on one document of its kind',
    () async {
      for (final key in DemoSpaceKey.values) {
        final space = visit.fixture.space(key);
        final quotes = await look
            .read(customerQuoteRepositoryProvider)
            .quotes(key.id);
        final orders = await look
            .read(customerOrderRepositoryProvider)
            .orders(key.id);
        final numbers = {
          'invoices and credit notes': [
            for (final i in space.money.invoices) i.number,
          ],
          'quotes': [for (final q in quotes) q.reference ?? ''],
          'orders': [for (final o in orders.orders) o.reference ?? ''],
          'purchase orders': [
            for (final o in visit.fixture.stores.at(key).orders.orders)
              o.reference,
          ],
          'members': [
            for (final m in [
              space.workspaces.myMember,
              ...space.workspaces.otherMembers,
            ])
              m.memberNumber,
          ],
        };
        for (final MapEntry(key: kind, value: of) in numbers.entries) {
          expect(_twice(of), isEmpty, reason: '$kind of ${key.name}');
        }
      }
    },
  );

  test(
    'in every business a customer stands once, by name and by e-mail address',
    () {
      for (final key in DemoSpaceKey.values) {
        final customers = visit.fixture.stores
            .at(key)
            .billingCustomers
            .of(key.id);
        expect(
          _twice([for (final c in customers) _read(c.displayName)]),
          isEmpty,
          reason: 'names in ${key.name}',
        );
        expect(
          _twice([for (final c in customers) _read(c.draft.email)]),
          isEmpty,
          reason: 'addresses in ${key.name}',
        );
      }
    },
  );

  test('what happened, happened by the day of the Demo', () async {
    final now = visit.fixture.seededAt;
    final late = <String>[];
    void past(String what, DateTime? at) {
      if (at != null && at.isAfter(now)) late.add('$what $at');
    }

    for (final key in DemoSpaceKey.values) {
      final space = visit.fixture.space(key);
      for (final i in space.money.invoices) {
        past('${key.name} invoice ${i.number}', i.issuedAt);
      }
      for (final e in space.money.ledger) {
        past('${key.name} entry ${e.id}', e.createdAt);
      }
      for (final e in space.events.events) {
        past('${key.name} event ${e.id}', e.createdAt);
      }
      for (final o in visit.fixture.stores.at(key).orders.orders) {
        past('${key.name} purchase order ${o.reference}', o.createdAt);
        past('${key.name} purchase order ${o.reference} sent', o.sentAt);
        past(
          '${key.name} purchase order ${o.reference} cancelled',
          o.cancelledAt,
        );
      }
      for (final o
          in (await look.read(customerOrderRepositoryProvider).orders(key.id))
              .orders) {
        past('${key.name} order ${o.reference}', o.revisions.first.orderedOn);
      }
      for (final q
          in await look.read(customerQuoteRepositoryProvider).quotes(key.id)) {
        past('${key.name} quote ${q.reference}', q.revisions.first.issuedOn);
      }
      for (final b in await look.read(tillBoardPortProvider).boards(key.id)) {
        past('${key.name} last contact of ${b.tillName}', b.lastSeen);
      }
    }
    expect(late, isEmpty);
  });
}
