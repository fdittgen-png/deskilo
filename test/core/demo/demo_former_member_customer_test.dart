// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Somebody who leaves as a member stays a customer in the Demo: Callum Lindsay left Studio Brighton and is invoiced there
// since, and Ellie Hughes, who still owes the invoice of her course, is proposed as a customer when her membership ends.
// She is walked through the whole way: ended, among the customers, invoiced, archived, brought back from her page, and
// never booked.
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/fixture_clock.dart';
import 'package:deskilo/core/demo/data/money/demo_payment_apply.dart' show demoStillDue;
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_studio_course.dart';
import 'package:deskilo/core/demo/seed/demo_studio_former_customer.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/invoice_book_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart' show sessionClientsPortProvider;
import 'package:deskilo/features/sessions/providers/session_desk_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/demo_studio.dart';

/// Taps [key] once it is in view, and lets the page settle.
Future<void> _tap(WidgetTester tester, String key) async {
  final what = find.byKey(ValueKey(key));
  await tester.ensureVisible(what);
  await tester.pumpAndSettle();
  await tester.tap(what);
  await tester.pumpAndSettle();
}

/// A yoga mat sold to [memberId].
StandaloneDraft _matFor(String memberId) {
  final today = kTestNow;
  return StandaloneDraft(
    subjectMemberId: memberId,
    serviceDate: today,
    dueOn: today,
    lines: const [
      StandaloneLine(description: 'Yoga mat', quantity: '1', unitCode: 'piece', unitLabel: 'pc', unitPrice: '32.00'),
    ],
  );
}

/// The facts the Demo gives of [memberId] in the space [key].
Future<FormerMemberFacts> _facts(DemoFixture fixture, DemoSpaceKey key, String memberId) =>
    fixture.stores.at(key).billingCustomers.formerMemberFacts(key.id, memberId);

void main() {
  group('the Demo reads its own invoices and orders', () {
    test('an invoice that is still due proposes yes, a paid or voided one does not', () async {
      final fixture = DemoFixture.build();
      final DemoMoney money = fixture.space(DemoSpaceKey.studio).money;
      final ellie = demoStudioCoursePaid.memberId;
      expect((await _facts(fixture, DemoSpaceKey.studio, ellie)).openInvoice, isTrue);
      final at = money.invoices.indexWhere((i) => i.id == demoStudioCourseInvoiceId);
      money.invoices[at] = money.invoices[at].copyWith(voidedAt: money.clock());
      expect(money.invoices.where((i) => i.memberId == ellie), hasLength(greaterThan(1)), reason: 'the others are paid');
      expect(money.invoices.where((i) => i.memberId == ellie && !i.isVoided && demoStillDue(money, i) > 0), isEmpty);
      final facts = await _facts(fixture, DemoSpaceKey.studio, ellie);
      expect((facts.openInvoice, facts.proposed), (false, false));
    });

    test('a confirmed order proposes yes, a draft does not', () async {
      final fixture = DemoFixture.build();
      final store = fixture.stores.at(DemoSpaceKey.home).billingCustomers;
      expect(store.hasRunningOrder('demo-customer-lumi'), isTrue, reason: 'beans were ordered today');
      expect(store.hasRunningOrder('nobody'), isFalse);
    });
  });

  test('Callum left the studio and is invoiced there since, on the record he had', () async {
    final fixture = DemoFixture.build();
    final studio = fixture.space(DemoSpaceKey.studio);
    final left = studio.workspaces.membersLeftOn[demoStudioFormerCustomerId]!;
    expect(studio.workspaces.otherMembers.singleWhere((m) => m.id == demoStudioFormerCustomerId).status, MemberStatus.exited);
    final [callum] = await fixture.stores.at(DemoSpaceKey.studio).billingCustomers.fetch(demoStudioSpaceId);
    expect((callum.displayName, callum.formerMember, callum.leftOn), ('Callum LINDSAY', true, left));
    final his = studio.money.invoices.where((i) => i.memberId == demoStudioFormerCustomerId);
    expect(his.where((i) => i.issuedAt.isAfter(left)).map((i) => i.number), [demoStudioFormerCustomerInvoiceNumber]);
    expect(his.where((i) => i.issuedAt.isBefore(left)), isNotEmpty, reason: 'before and after on one record');
  });

  testWidgets('Ellie leaves, stays a customer, is invoiced, archived and brought back, and is never booked', (tester) async {
    tester.view.physicalSize = const Size(1440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ellie = demoStudioCoursePaid.memberId;
    final page = Routes.member(ellie);
    final demo = await pumpDemoStudio(tester, await enterDemoStudio(tester), location: page);

    // her course is still to be paid, so the answer is yes before anybody touched it
    await _tap(tester, 'member-page-end-membership');
    final question = find.byKey(const ValueKey('end-membership-customer'));
    final group = find.descendant(of: question, matching: find.byType(RadioGroup<bool>));
    expect(tester.widget<RadioGroup<bool>>(group).groupValue, isTrue);
    expect(find.byKey(const ValueKey('end-membership-why')), findsOneWidget);
    await _tap(tester, 'end-membership-confirm');
    // the answer went through in the same step, and her page says so
    expect(find.byKey(const ValueKey('former-member-customer')), findsOneWidget);
    expect(find.text('Was a member until May 2026'), findsOneWidget);

    Future<BillingParty> listed() async {
      final all = await demo.refresh(billingCustomersProvider(demoStudioSpaceId).future);
      return all.singleWhere((c) => c.subjectId == ellie);
    }

    // among the customers, with until when she was a member
    demo.read(routerProvider).go(Routes.moneyCustomers);
    await tester.pumpAndSettle();
    // a customer is listed with the family name in capitals
    expect(find.textContaining('Ellie HUGHES'), findsOneWidget);
    expect(find.textContaining('Was a member until'), findsNWidgets(2), reason: 'Callum and Ellie');

    // invoiced on the same record
    Future<int> invoices() async =>
        (await demo.refresh(invoicesProvider.future)).where((i) => i.memberId == ellie).length;
    final before = await invoices();
    final commands = demo.read(standaloneInvoiceCommandsProvider);
    expect(before, greaterThan(0));
    final draft = await commands.saveDraft(workspaceId: demoStudioSpaceId, draft: _matFor(ellie));
    await commands.issue(
      workspaceId: demoStudioSpaceId,
      draftId: draft.draftId,
      revision: draft.revision,
      requestId: 'ellie-after-leaving',
    );
    expect(await invoices(), before + 1);

    // archived, and brought back from her page
    final archived = await demo.read(billingCustomerCommandProvider).archive(demoStudioSpaceId, await listed(), archived: true);
    expect(archived, isA<CommandDone<void>>());
    expect((await listed()).archived, isTrue);
    demo.read(routerProvider).go(page);
    await tester.pumpAndSettle();
    expect(find.text('Bring back as a customer'), findsOneWidget);
    await _tap(tester, 'former-member-keep');
    await _tap(tester, 'keep-former-member-confirm');
    expect((await listed()).archived, isFalse);

    // a customer is not somebody the studio books: neither at the desk nor as the member she was
    final desk = await demo.read(deskCustomersPortProvider).read(demoStudioSpaceId);
    expect(desk.customers.map((c) => c.memberId), allOf(isNotEmpty, isNot(contains(ellie))));
    // the search of a class booked and a pass sold for somebody
    final clients = demo.read(sessionClientsPortProvider);
    for (final name in ['Ellie', 'Callum']) {
      expect(await clients.find(demoStudioSpaceId, name), isEmpty, reason: '$name left');
    }
    expect(find.byKey(const ValueKey('former-member-customer')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
