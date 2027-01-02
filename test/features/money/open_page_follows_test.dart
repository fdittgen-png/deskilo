// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: an open page shows what was just done without being opened again. The sum received after a payment, the last
// export after an export, the name of a customer made at the desk, and the count of a class in the list beside its roster.
import 'package:deskilo/app/realtime_invalidations.dart';
import 'package:deskilo/core/demo/data/book_period_repository.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/recorded_payments.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/book_period_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/recorded_payments_providers.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/providers/session_course_providers.dart' show refreshCourses;
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

/// The payments the server would list; a test adds one.
class _Payments implements RecordedPaymentsRepository {
  final amounts = <int>[];

  /// How often the list was read.
  int reads = 0;

  @override
  Future<RecordedPaymentsPage> page(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
    RecordedPaymentsCursor? after,
    int? limit,
  }) async {
    reads++;
    return RecordedPaymentsPage(
      pageSize: 100,
      items: [
        for (final (i, minor) in amounts.indexed)
          RecordedPayment(
            id: 'p$i',
            matchedAt: DateTime.utc(2027, 1, 2, 9, i),
            amountMinor: minor,
            currency: 'EUR',
            invoiceId: 'i$i',
          ),
      ],
    );
  }
}

/// The customers of the business; a test adds one.
class _Customers implements BillingCustomerRepository {
  final all = <BillingParty>[];

  @override
  Future<List<BillingParty>> fetch(String workspaceId, {bool includeOneTime = false}) async => [...all];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// One class of the day with [booked] people in it.
class _Day implements SessionRosterPort {
  int booked = 1;

  @override
  Future<List<RosterDaySession>> day(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
    bool mine = false,
  }) async => [
    RosterDaySession(
      id: 's1',
      startsAt: DateTime.utc(2027, 1, 4, 9),
      endsAt: DateTime.utc(2027, 1, 4, 10),
      state: RosterSessionState.scheduled,
      service: 'Yin',
      practitioner: 'Camille',
      capacity: 8,
      booked: booked,
      attended: 0,
    ),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A container closed with the test, with [overrides] beside the usual ones, which read the payments of [payments] and the classes
/// of [roster].
ProviderContainer _container({List<dynamic> overrides = const [], _Payments? payments, _Day? roster}) {
  final container = ProviderContainer(
    overrides: [...standardTestOverrides(recordedPayments: payments, sessionRoster: roster), ...overrides.cast()],
  );
  addTearDown(container.dispose);
  return container;
}

/// Waits until the matches and the sum of [window] in [container] were read.
Future<void> _settle(ProviderContainer container, ({String workspaceId, DateTime from, DateTime to}) window) async {
  await container.read(invoiceMatchesProvider.future);
  await container.pump();
  await container.read(receivedPaymentsProvider(window).future);
}

/// What a change of [table] reads again, as the live feed does it.
void _changed(ProviderContainer container, String table) =>
    invalidationFor(table).providers.forEach(container.invalidate);

void main() {
  final january = (workspaceId: 'ws-1', from: DateTime(2027), to: DateTime(2027, 1, 31));

  group('the sum received', () {
    for (final table in ['ledger_entries', 'invoices', 'invoice_matches']) {
      test('follows a change of $table', () async {
        final payments = _Payments();
        final container = _container(payments: payments)
          ..listen(receivedPaymentsProvider(january), (_, _) {});
        expect(await container.read(receivedPaymentsProvider(january).future), isEmpty);

        payments.amounts.add(12000);
        _changed(container, table);

        expect((await container.read(receivedPaymentsProvider(january).future)).single.minor, 12000);
      });
    }

    test('follows the matches every payment and refund of this app reads again, and is read once when the page opens', () async {
      final payments = _Payments();
      final container = _container(
        payments: payments,
        overrides: [invoiceMatchesProvider.overrideWith((ref) async => const {})],
      )
        ..listen(invoiceMatchesProvider, (_, _) {})
        ..listen(receivedPaymentsProvider(january), (_, _) {});
      await _settle(container, january);
      expect(payments.reads, 1);

      payments.amounts.add(12000);
      container.invalidate(invoiceMatchesProvider);
      await _settle(container, january);

      expect((await container.read(receivedPaymentsProvider(january).future)).single.minor, 12000);
      expect(payments.reads, 2);
    });
  });

  test('the last export is the one just made', () async {
    final container = _container(overrides: [bookPeriodRepositoryProvider.overrideWithValue(FakeBookPeriodRepository(today: DateTime(2027, 1, 2)))])
      ..listen(bookPeriodsProvider('ws-1'), (_, _) {});
    final before = (await container.read(bookPeriodsProvider('ws-1').future)).exports.length;

    await container
        .read(bookPeriodCommandProvider)
        .logExport('ws-1', formatId: 'fec', year: 2026, content: 'a\nb\n', documents: 1);

    final after = await container.read(bookPeriodsProvider('ws-1').future);
    expect(after.exports, hasLength(before + 1));
  });

  test('a customer made at the desk has their name in the rows of the open money page', () async {
    final customers = _Customers();
    final container = _container(overrides: [billingCustomerRepositoryProvider.overrideWithValue(customers)])
      ..listen(billingCustomersProvider('ws-1'), (_, _) {});
    expect(await container.read(billingCustomersProvider('ws-1').future), isEmpty);

    customers.all.add(
      const BillingParty(subjectId: 'c-new', revision: 1, draft: BillingPartyDraft(firstName: 'Lina', lastName: 'Morel')),
    );
    _changed(container, 'members');

    expect((await container.read(billingCustomersProvider('ws-1').future)).single.displayName, 'Lina MOREL');
  });

  test('the list beside the roster counts who was booked with a course', () async {
    final day = _Day();
    final container = _container(roster: day);
    final key = (workspaceId: 'ws-1', day: DateTime(2027, 1, 4), mine: false);
    container.listen(rosterDayProvider(key), (_, _) {});
    expect((await container.read(rosterDayProvider(key).future)).single.booked, 1);

    day.booked = 2;
    refreshCourses(container.invalidate, 'ws-1');

    expect((await container.read(rosterDayProvider(key).future)).single.booked, 2);
  });
}
