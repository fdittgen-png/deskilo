// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Joining two records in the Demo does what the server does: what lies ahead goes to the record that stays, documents stay,
// and a separation brings back what was not used.
import 'package:deskilo/app/record_joining/record_joining_providers.dart';
import 'package:deskilo/core/demo/data/demo_record_joinings.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/core/demo/seed/demo_two_records_seed.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/parties/record_joining.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_visit.dart';

void main() {
  late ProviderContainer look;
  late String ws;
  late List<BillingParty> customers;

  /// How many open documents the statement of the record [id] lists.
  Future<int> lines(String id) async =>
      [
        for (final c in (await look.read(customerStatementReaderProvider).read(ws, id, look.read(clockProvider).now())).currencies)
          ...c.lines,
      ].length;

  /// Opens the Demo's reference business with the second record of Margaux Delorme, and names two of its customers that
  /// can be joined: the one that goes has classes ahead.
  Future<(String, String, RecordJoinPreview)> pair() async {
    look = await DemoVisit().startOver();
    addTearDown(look.dispose);
    ws = (await look.read(currentWorkspaceProvider.future))!.id;
    (look.read(billingCustomerRepositoryProvider) as FakeBillingCustomerRepository).seed(ws, demoDelormeAgain);
    customers = await look.read(billingCustomerRepositoryProvider).fetch(ws);
    final joinings = look.read(recordJoiningsProvider);
    for (final a in customers) {
      for (final b in customers.where((b) => b.subjectId != a.subjectId)) {
        final seen = await joinings.preview(ws, one: a.subjectId, other: b.subjectId);
        if (seen.oneStays.refused.isNotEmpty || (seen.oneStays.effect.moves['bookings'] ?? 0) == 0) continue;
        // whoever opens the page of the record that goes finds the classes it starts with
        await look.read(sessionBookingPortProvider).bookingsOf(ws, b.subjectId);
        return (a.subjectId, b.subjectId, await joinings.preview(ws, one: a.subjectId, other: b.subjectId));
      }
    }
    fail('no two customers of the Demo can be joined');
  }

  test('the classes ahead go to the record that stays and come back with a separation', () async {
    final (stays, goes, seen) = await pair();
    final book = look.read(sessionBookingPortProvider) as DemoSessionBooking;
    final (before, ofGoing) = (book.bookingsAheadOf(stays).length, book.bookingsAheadOf(goes).length);
    (int, int) booked() => (book.bookingsAheadOf(stays).length, book.bookingsAheadOf(goes).length);
    final moving = seen.oneStays.effect.moves['bookings'] ?? 0;
    expect(moving, greaterThan(0));
    final joinings = look.read(recordJoiningsProvider);
    final done = await joinings.join(ws, stays: stays, goes: goes, revision: seen.oneStays.revision, requestId: 'r-1');
    expect(booked(), (before + moving, ofGoing - moving));
    await joinings.separate(ws, joiningId: done.id, requestId: 'r-2');
    expect(booked(), (before, ofGoing));
  });

  test('a pass that was used after it moved keeps the two together, and an untouched one goes back', () async {
    final owner = {'pass': 'b'};
    var left = 5;
    final joinings = DemoRecordJoinings(
      me: 'me',
      recordOf: (_, id) => (
        number: id, fields: const {}, moves: const {}, invoices: 0, pastClasses: 0, hasLogin: false, isMember: false,
      ),
      parts: [
        DemoJoinPart(
          kind: 'passes',
          table: 'session_entitlements',
          ahead: (_, id) => [for (final MapEntry(:key, :value) in owner.entries) if (value == id) key],
          move: (_, row, to) => owner[row] = to,
          stands: (_, _) => '$left',
        ),
      ],
    );
    Future<RecordJoined> join(String request) async {
      final way = (await joinings.preview('ws', one: 'a', other: 'b')).oneStays;
      return joinings.join('ws', stays: 'a', goes: 'b', revision: way.revision, requestId: request);
    }

    final first = await join('r-1');
    expect(first.effect.moves, {'passes': 1});
    expect(owner['pass'], 'a');
    await joinings.separate('ws', joiningId: first.id, requestId: 's-1');
    expect(owner['pass'], 'b');
    final second = await join('r-2');
    left--;
    await expectLater(
      joinings.separate('ws', joiningId: second.id, requestId: 's-2'),
      throwsA(isA<Refusal>().having((Refusal e) => recordJoinRefusalOf(e)?.used, 'used', ['session_entitlements'])),
    );
    expect(owner['pass'], 'a');
  });

  test('the joined customer is listed no more, and the members name where it went', () async {
    final (stays, goes, seen) = await pair();
    await look.read(recordJoiningsProvider).join(ws, stays: stays, goes: goes, revision: seen.oneStays.revision, requestId: 'r-1');
    expect([for (final c in await look.read(billingCustomerRepositoryProvider).fetch(ws)) c.subjectId], isNot(contains(goes)));
    look.invalidate(workspaceMembersProvider);
    expect((await look.read(joinedRecordsProvider.future)).into, {goes: stays});
  });

  test('the statement of the record that stays holds the open invoices of both', () async {
    look = await DemoVisit().startOver();
    addTearDown(look.dispose);
    ws = (await look.read(currentWorkspaceProvider.future))!.id;
    // who owes something, whether or not the rules of a joining let the two go together
    final open = <String, int>{};
    for (final id in {for (final i in await look.read(invoicesProvider.future)) i.memberId}) {
      if (await lines(id) case final n when n > 0) open[id] = n;
    }
    final [stays, goes, ...] = open.keys.toList();
    (look.read(workspaceRepositoryProvider) as FakeWorkspaceRepository).joinedInto[goes] = stays;
    expect(await lines(stays), open[stays]! + open[goes]!);
  });
}
