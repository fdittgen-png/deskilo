// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4583 -- the customer of a counter sale: a member named before or after the first line, sent with every draft as the
// receipt's financial subject, kept by a made sale, and gone for the next customer. The till's customer-and-note control
// picks the member by name, takes the customer away again, and says so where the business names a customer on every sale.
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/presentation/till_note_dialog.dart';
import 'package:deskilo/features/money/presentation/till_session.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

const _ada = TillCustomer(id: 'm-ada', name: 'Ada Lovelace');
const _grace = TillCustomer(id: 'm-grace', name: 'Grace Hopper');

/// The Demo's till, keeping the header of the last draft it priced.
class _Seen extends DemoTill {
  _Seen() : super(country: 'FR', currency: 'EUR', vatPercent: 20);

  TillDraftHeader? header;

  @override
  Future<TillDraft> draft(
    String workspaceId, {
    required String requestId,
    required List<TillLine> lines,
    String? receiptId,
    int? expectedRevision,
    TillDraftHeader header = const TillDraftHeader(),
  }) {
    this.header = header;
    return super.draft(
      workspaceId,
      requestId: requestId,
      lines: lines,
      receiptId: receiptId,
      expectedRevision: expectedRevision,
      header: header,
    );
  }
}

void main() {
  test('the header names the customer as the financial subject, and nothing for nobody', () {
    expect(const TillDraftHeader(customerId: 'm-ada').toJson(), {
      'financial_subject_id': 'm-ada',
    });
    expect(const TillDraftHeader(tillId: 't').toJson(), {'till_id': 't'});
  });

  test('the customer goes with every draft, a made sale keeps it, and the next customer starts without one', () async {
    final till = _Seen();
    final s = TillSession(port: till, workspaceId: 'ws-1');
    addTearDown(s.dispose);

    await s.setCustomer(_ada);
    expect(till.header, isNull, reason: 'an empty basket sends nothing');

    await s.add(itemId: 'demo-item-milk', name: 'Oat milk', unit: 'l');
    expect(
      till.header!.customerId,
      'm-ada',
      reason: 'the first draft carries the customer named before it',
    );

    await s.setCustomer(_grace);
    expect(
      till.header!.customerId,
      'm-grace',
      reason: 'another customer prices the basket again',
    );

    await s.setCustomer(null);
    expect(
      till.header!.customerId,
      isNull,
      reason: 'nobody takes the customer away',
    );

    await s.setCustomer(_ada);
    await s.payCash(s.state.value.draft!.totals.grossMinor);
    expect(s.state.value.sold, isNotNull);
    await s.setCustomer(_grace);
    expect(s.customer.value, _ada, reason: 'a sale made keeps its customer');

    s.next();
    expect(s.customer.value, isNull);
  });

  group('the customer-and-note control', () {
    // built inside each test: the session's queue runs in the test's fake-async zone, never in setUp's real one
    late TillSession session;
    Future<void> pump(WidgetTester tester, {bool required = false}) {
      session = TillSession(port: _Seen(), workspaceId: 'ws-1');
      addTearDown(session.dispose);
      return pumpApp(
        tester,
        Scaffold(body: TillNoteControl(session: session)),
        overrides: [
          tillCustomersProvider.overrideWith(
            (ref, _) => const AsyncData([_ada, _grace]),
          ),
          counterCustomerRequiredProvider.overrideWith((ref, _) => required),
        ],
      );
    }

    testWidgets('picks a member by name, shows it, and takes it away again', (
      tester,
    ) async {
      await pump(tester);
      await tester.pumpAndSettle();
      expect(find.text(_en.tillCustomerAdd), findsOneWidget);
      expect(
        find.byKey(const ValueKey('till-customer-required')),
        findsNothing,
      );

      await tester.tap(find.byKey(const ValueKey('till-customer-edit')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('till-customer-search')),
          matching: find.byType(TextField),
        ),
        'hop',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('till-customer-m-ada')),
        findsNothing,
        reason: 'the search narrows the members',
      );
      await tester.tap(find.byKey(const ValueKey('till-customer-m-grace')));
      await tester.pumpAndSettle();
      expect(session.customer.value, _grace);
      expect(find.byKey(const ValueKey('till-customer-name')), findsOneWidget);
      expect(find.text('Grace Hopper'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('till-customer-edit')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('till-customer-none')));
      await tester.pumpAndSettle();
      expect(session.customer.value, isNull);
      expect(find.byKey(const ValueKey('till-customer-name')), findsNothing);
    });

    testWidgets(
      'says so while no customer is named where the business names one on every sale',
      (tester) async {
        await pump(tester, required: true);
        await tester.pumpAndSettle();
        expect(find.text(_en.tillCustomerRequired), findsOneWidget);
        await session.setCustomer(_ada);
        await tester.pumpAndSettle();
        expect(find.text(_en.tillCustomerRequired), findsNothing);
      },
    );
  });
}
