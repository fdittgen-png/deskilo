// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where a customer is chosen, somebody who left as a member stands among them with until when they were one, exactly as
// long as they are a customer: on a document, a project, an engagement, the hire of a room and a sale at the till. Where a
// member is chosen, for a place or a room of their own, they are not offered at all.
import 'dart:async';

import 'package:deskilo/app/till_wiring.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/features/money/application/service_fulfilment_commands.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/service_fulfilment.dart';
import 'package:deskilo/features/money/presentation/engagements/direct_engagement_sheet.dart';
import 'package:deskilo/features/money/presentation/standalone/document_customer_field.dart';
import 'package:deskilo/features/money/presentation/till_note_dialog.dart';
import 'package:deskilo/features/money/presentation/till_session.dart';
import 'package:deskilo/features/money/presentation/till_web_print.dart' show counterReceiptMemberName;
import 'package:deskilo/features/money/providers/billing_customer_names.dart' show billingCustomersReadableProvider;
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/presentation/project_editor.dart';
import 'package:deskilo/features/reservations/presentation/seat_tap/seat_tap_rules.dart';
import 'package:deskilo/features/reservations/presentation/space_subjects.dart';
import 'package:deskilo/features/sessions/presentation/widgets/session_room_hire_customer_card.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// Left in March 2026 and is a customer since.
final _anna = BillingParty(
  subjectId: 'm-anna',
  revision: 1,
  draft: const BillingPartyDraft(company: 'Anna Design'),
  status: 'exited',
  formerMember: true,
  leftOn: DateTime(2026, 3, 14),
);

/// Left too, and is no customer any more.
final _gone = BillingParty(
  subjectId: 'm-gone',
  revision: 1,
  draft: const BillingPartyDraft(company: 'Gone Studio'),
  status: 'exited',
  formerMember: true,
  leftOn: DateTime(2026, 3, 14),
  archived: true,
);

const _until = 'Was a member until March 2026';
const _inOneLine = 'Anna Design · $_until';

/// Somebody of the business whose membership is [status].
Member _member(String id, MemberStatus status, {bool isOwner = false}) => Member(
  id: id,
  workspaceId: 'ws-1',
  userId: 'user-$id',
  isAdmin: isOwner,
  isOwner: isOwner,
  status: status,
  subscriptionPct: 50,
);

/// Owen owns the business and Mia is a member; Anna and the other one left.
final _members = [
  _member('m-owen', MemberStatus.active, isOwner: true),
  _member('m-mia', MemberStatus.active),
  _member('m-anna', MemberStatus.exited),
  _member('m-gone', MemberStatus.exited),
];

const _names = {'m-owen': 'Owen', 'm-mia': 'Mia', 'm-anna': 'Anna Design', 'm-gone': 'Gone Studio'};

/// The business with its members and both who left; the reader sees its customers where they are [readable].
List<Override> _business({bool readable = true}) => [
  ...standardTestOverrides(),
  billingCustomerRepositoryProvider.overrideWithValue(
    FakeBillingCustomerRepository()
      ..seed('ws-1', _anna)
      ..seed('ws-1', _gone),
  ),
  billingCustomersReadableProvider.overrideWithValue(readable),
  workspaceMembersProvider.overrideWith((ref) async => _members),
  memberNamesProvider.overrideWith((ref) async => _names),
  myMemberProvider.overrideWith((ref) async => _members.first),
];

Finder _key(String key) => find.byKey(ValueKey(key));

/// Shows a button of the business that opens [open], and presses it.
Future<void> _open(WidgetTester tester, void Function(BuildContext context) open) async {
  await pumpApp(
    tester,
    Scaffold(
      body: Builder(builder: (context) => TextButton(onPressed: () => open(context), child: const Text('open'))),
    ),
    size: const Size(900, 1400),
    overrides: _business(),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// Opens the list under [key] and expects Anna in it with her line, and the other one not at all.
Future<void> _expectAnnaOnly(WidgetTester tester, Finder key) async {
  await tester.ensureVisible(key);
  await tester.tap(key);
  await tester.pumpAndSettle();
  expect(find.text(_inOneLine), findsWidgets);
  expect(find.textContaining('Gone Studio'), findsNothing);
}

/// The customers an engagement is offered; nothing is sent.
class _NoRepository extends Fake implements ServiceFulfilmentRepository {}

void main() {
  testWidgets('an invoice, an offer, an order and the hire of a place', (tester) async {
    await pumpApp(
      tester,
      Scaffold(
        body: DocumentCustomerField(
          keyPrefix: 'doc',
          workspaceId: 'ws-1',
          value: null,
          hint: 'Customer',
          onChanged: (_) {},
          onRecordChanged: () {},
        ),
      ),
      overrides: _business(),
    );
    await tester.pumpAndSettle();
    await tester.tap(_key('doc-customer'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: _key('customer-pick-m-anna'), matching: find.text(_until)), findsOneWidget);
    expect(_key('customer-pick-m-gone'), findsNothing);
    expect(_key('customer-pick-m-mia'), findsOneWidget);
  });

  testWidgets('a project', (tester) async {
    await _open(
      tester,
      (context) => unawaited(
        openProjectEditor(
          context,
          ProjectEditorRequest(
            workspaceId: 'ws-1',
            kind: ProjectKind.project,
            day: DateTime(2026, 5, 13),
            scope: const ProjectEditorScope(book: ProjectBook()),
          ),
        ),
      ),
    );
    await _expectAnnaOnly(tester, _key('project-field-customer'));
  });

  testWidgets('an engagement', (tester) async {
    await _open(
      tester,
      (context) => unawaited(
        showDirectEngagementSheet(
          context,
          commands: ServiceFulfilmentCommands(_NoRepository()),
          workspaceId: 'ws-1',
          customers: [_anna],
        ),
      ),
    );
    await _expectAnnaOnly(tester, _key('engagement-direct-customer'));
  });

  testWidgets('the rooms a teacher hires', (tester) async {
    await _open(
      tester,
      (context) => unawaited(
        SessionRoomHireCustomerCard.choose(
          context,
          const SessionRoomHireCustomerCard(workspaceId: 'ws-1', practitionerId: 'emil', name: 'Emil Brandt'),
          [_anna, _gone],
          null,
        ),
      ),
    );
    await _expectAnnaOnly(tester, _key('room-hire-customer-field'));
  });

  group('a sale at the till', () {
    /// The customer of a sale, asked for by whoever may read the customers or not.
    Future<void> pick(WidgetTester tester, {bool readable = true}) async {
      final session = TillSession(
        port: DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20),
        workspaceId: 'ws-1',
      );
      addTearDown(session.dispose);
      await pumpApp(
        tester,
        Scaffold(body: TillNoteControl(session: session)),
        overrides: [
          ..._business(readable: readable),
          tillCustomersFromApp,
        ],
      );
      await tester.pumpAndSettle();
      await tester.tap(_key('till-customer-edit'));
      await tester.pumpAndSettle();
      expect(_key('till-customer-m-mia'), findsOneWidget);
      expect(_key('till-customer-m-gone'), findsNothing);
    }

    testWidgets('is made to somebody who left while they are a customer', (tester) async {
      await pick(tester);
      expect(find.descendant(of: _key('till-customer-m-anna'), matching: find.text(_until)), findsOneWidget);
    });

    testWidgets('is offered nobody who left where the customers may not be read', (tester) async {
      await pick(tester, readable: false);
      expect(_key('till-customer-m-anna'), findsNothing);
    });

    testWidgets('still names whoever left on the receipt they have', (tester) async {
      late WidgetRef read;
      await pumpApp(
        tester,
        Consumer(
          builder: (context, ref, _) {
            read = ref;
            ref.watch(tillCustomersProvider('ws-1'));
            return const SizedBox.shrink();
          },
        ),
        overrides: [..._business(), tillCustomersFromApp],
      );
      await tester.pumpAndSettle();
      expect(counterReceiptMemberName(read, 'ws-1', 'm-gone'), 'Gone Studio');
    });
  });

  group('who left is not offered', () {
    test('a place booked for somebody', () {
      expect(bookingCandidatesOf(_members, _names, mayActForOthers: true).map((c) => c.id), ['m-owen', 'm-mia']);
    });

    testWidgets('a room or a desk of their own', (tester) async {
      late WidgetRef read;
      await pumpApp(
        tester,
        Consumer(
          builder: (context, ref, _) {
            read = ref;
            ref
              ..watch(workspaceMembersProvider)
              ..watch(memberNamesProvider)
              ..watch(myMemberProvider);
            return const SizedBox.shrink();
          },
        ),
        overrides: _business(),
      );
      await tester.pumpAndSettle();
      expect(spaceAssignmentCandidates(read).map((c) => c.id), ['m-owen', 'm-mia']);
    });
  });
}
