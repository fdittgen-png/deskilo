// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Joining two records of one person: choosing the other record, both side by side, the reasons against it with what can be
// done, and a retry that joins once.
import 'dart:async';

import 'package:deskilo/app/record_joining/record_join_compare.dart';
import 'package:deskilo/app/record_joining/record_join_words.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/core/parties/record_joining.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import 'record_join_kit.dart';

final _en = AppLocalizationsEn();
final _open = find.byKey(const ValueKey('record-join-open'));
final _join = find.byKey(const ValueKey('record-join-confirm'));

/// Opens the task (showRecordJoin) and in it the comparison of Anna with the customer c-1.
Future<void> _compare(WidgetTester tester) async {
  await tapAndSettle(tester, _open);
  await tapAndSettle(tester, find.byKey(const ValueKey('record-join-choice-c-1')));
}

/// Whether the button that joins can be pressed.
bool _mayJoin(WidgetTester tester) => tester.widget<FilledButton>(_join).onPressed != null;

void main() {
  testWidgets('the button to join comes once the roles above it are all read, so it does not move under the finger', (tester) async {
    final customers = Completer<List<BillingParty>>();
    await JoinKit().pump(tester, overrides: [billingCustomersWithOneTimeProvider('ws-1').overrideWith((ref) => customers.future)]);
    expect(find.byKey(const ValueKey('person-roles')), findsOneWidget);
    expect(_open, findsNothing);
    customers.complete(const []);
    await tester.pumpAndSettle();
    expect(_open, findsOneWidget);
  });

  testWidgets('two records that differ are shown side by side, and joining sends the revision that was read', (tester) async {
    final kit = JoinKit();
    await kit.pump(tester);
    final read = await kit.joinings.preview('ws-1', one: 'anna', other: 'c-1');
    await _compare(tester);
    final city = find.byKey(const ValueKey('record-join-field-city'));
    expect(find.descendant(of: city, matching: find.text('Lyon')), findsOneWidget);
    expect(find.descendant(of: city, matching: find.text('Paris')), findsOneWidget);
    expect(find.byKey(const ValueKey('record-join-field-email')), findsNothing, reason: 'both hold the same');
    await tapAndSettle(tester, _join);
    final asked = kit.joinings.asked.single;
    expect((asked.stays, asked.goes, asked.revision), ('anna', 'c-1', read.oneStays.revision));
  });

  testWidgets('the section and the page that compares lead to the guide', (tester) async {
    await JoinKit().pump(tester);
    /// The guide section the one help symbol inside [part] opens.
    String? leadsTo(String part) => tester
        .widget<HelpDot>(find.descendant(of: find.byKey(ValueKey(part)), matching: find.byType(HelpDot)))
        .anchor;
    expect(leadsTo('record-joining'), 'user.members.two-records');
    await _compare(tester);
    expect(leadsTo('record-join-compare'), 'user.members.two-records');
  });

  testWidgets('what moves and what stays is said in words', (tester) async {
    await JoinKit(moves: const {'passes': 2, 'bookings': 1}, invoices: 14).pump(tester);
    await _compare(tester);
    expect(find.text('1 coming class and 2 passes move.'), findsOneWidget);
    expect(find.text(_en.recordJoinInvoicesStay(14)), findsOneWidget);
  });

  testWidgets('a reason against it is said with what can be done, and nothing can be joined', (tester) async {
    await JoinKit(annaFields: const {'vat_id': 'FR 1'}, customerFields: const {'vat_id': 'FR 2'}).pump(tester);
    await _compare(tester);
    expect(find.text(recordJoinReasonText(_en, 'vat_id')), findsOneWidget);
    expect(_mayJoin(tester), isFalse);
  });

  testWidgets('the other way round is offered in words where it is possible', (tester) async {
    await JoinKit().pump(tester);
    await _compare(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('record-join-stays-c-1')));
    expect(find.text(recordJoinReasonText(_en, 'member_goes')), findsOneWidget);
    expect(find.byKey(const ValueKey('record-join-other-way')), findsOneWidget);
    expect(_mayJoin(tester), isFalse);
    await tapAndSettle(tester, find.byKey(const ValueKey('record-join-stays-anna')));
    expect(_mayJoin(tester), isTrue);
  });

  testWidgets('the record that can stay is chosen first, and it is said why the other cannot', (tester) async {
    await JoinKit().pump(tester);
    await _compare(tester);
    expect(_mayJoin(tester), isTrue);
    final why = find.byKey(const ValueKey('record-join-not-this-way'));
    expect(find.descendant(of: why, matching: find.text(recordJoinReasonText(_en, 'member_goes'))), findsOneWidget);
  });

  testWidgets('with both ways free nothing is said against either', (tester) async {
    const free = RecordJoinWay(refused: [], effect: RecordJoinEffect(moves: {}, invoices: 0, pastClasses: 0), open: {}, revision: 'r');
    await pumpApp(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: RecordJoinCompare(
            preview: const RecordJoinPreview(
              one: 'a', other: 'b', numbers: {}, differs: {}, notShown: [], oneStays: free, otherStays: free,
            ),
            tags: const {'a': 'Anna Berg, No. 7', 'b': 'Anna Berg, No. 12'},
            stays: 'a',
            onStays: (_) {},
          ),
        ),
      ),
    );
    expect(find.text(_en.recordJoinWhatHappens), findsOneWidget);
    expect(find.byKey(const ValueKey('record-join-not-this-way')), findsNothing);
  });

  testWidgets('a record changed since it was read is read again before anything is joined', (tester) async {
    final kit = JoinKit();
    await kit.pump(tester);
    await _compare(tester);
    kit.customerFields = const {'city': 'Nice', 'email': 'anna@example.org'};
    await tapAndSettle(tester, _join);
    expect(find.text(_en.recordJoinChanged), findsOneWidget);
    expect(find.text('Nice'), findsOneWidget);
    expect(await kit.joinings.open('ws-1'), isEmpty);
    await tapAndSettle(tester, _join);
    expect((await kit.joinings.open('ws-1')).single.goes, 'c-1');
  });

  testWidgets('a joining without an answer is tried again under the same request', (tester) async {
    final kit = JoinKit()..failAfterJoin = const TransportFailure('offline');
    await kit.pump(tester);
    await _compare(tester);
    await tapAndSettle(tester, _join);
    expect(find.text(_en.recordJoinNoAnswer), findsOneWidget);
    kit.failAfterJoin = null;
    await tapAndSettle(tester, _join);
    expect(kit.joinings.asked.map((a) => a.requestId).toSet(), hasLength(1));
    expect(await kit.joinings.open('ws-1'), hasLength(1));
    expect(_join, findsNothing);
  });

  testWidgets('a record that is joined already is not offered', (tester) async {
    final kit = JoinKit(customerFields: const {'company': 'Lumi'});
    final way = (await kit.joinings.preview('ws-1', one: 'c-2', other: 'c-1')).oneStays;
    await kit.joinings.join('ws-1', stays: 'c-2', goes: 'c-1', revision: way.revision, requestId: 'q');
    await kit.pump(tester);
    await tapAndSettle(tester, _open);
    expect(find.byKey(const ValueKey('record-join-choice-c-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('record-join-choice-c-1')), findsNothing);
    expect(find.byKey(const ValueKey('record-join-choice-anna')), findsNothing, reason: 'the record itself');
  });

  testWidgets('without both rights or without the function nobody is offered to join', (tester) async {
    await JoinKit(rights: const {WorkspacePermission.manageMembers}).pump(tester);
    expect(_open, findsNothing);
    await tester.pumpWidget(const SizedBox());
    await JoinKit(flags: const {'billingCustomers': false}).pump(tester);
    expect(_open, findsNothing);
  });

  test('every reason and every kind the server knows has words of its own', () {
    for (final reason in recordJoinReasonWords.keys) {
      expect(recordJoinReasonText(_en, reason), isNot(recordJoinReasonText(_en, 'new')), reason: reason);
    }
    for (final kind in recordJoinKinds) {
      expect(recordJoinKindText(_en, kind, 2), isNot(recordJoinKindText(_en, 'new', 2)), reason: kind);
    }
  });
}
