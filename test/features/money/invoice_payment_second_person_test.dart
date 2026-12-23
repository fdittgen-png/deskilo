// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A payment recorded on the invoice where the business asks a second person for payments, from the page, with the Demo's
// own commands and rules. On an owner's own invoice it waits and only a person who may decide it is offered "Confirm
// payment"; a rule that lets owners validate their own books it at once. On the invoice of a customer without a login
// the page offers nobody the decision: the second person takes it in the requests.
import 'package:deskilo/core/demo/data/decision_effects.dart';
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/features/events/domain/validation_policy.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/fake_event_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/invoices.dart' show seededMoney;
import '../../helpers/test_session.dart';

final _en = AppLocalizationsEn();

/// A person of the business; an owner, or an administrator.
Member _member(String id, {bool owner = false, bool admin = true}) =>
    Member(id: id, workspaceId: 'ws-1', userId: 'user-$id', isAdmin: admin, isOwner: owner, status: MemberStatus.active);

final _recorder = _member('recorder', owner: true);
final _second = _member('second', owner: true);
final _clerk = _member('clerk');

/// A customer without a login, who cannot confirm anything themselves.
final _customer = _member('member-1', admin: false).copyWith(userId: '');

Finder _k(String key) => find.byKey(ValueKey(key));

void main() {
  late FakeEventRepository events;
  late DemoMoney money;
  late Member me;

  /// The business with an open invoice of 100.00 to [to] and a rule that asks an owner for every payment. [itself]:
  /// owners may validate their own; [sequential]: one person after another.
  Future<void> business({Member? to, bool itself = false, bool sequential = false}) async {
    me = _recorder;
    events = FakeEventRepository(actor: () => me.id, decider: () => me)
      ..people = (() => [
        for (final m in [_recorder, _second, _clerk, _customer])
          (member: m, name: m.id, rights: m.isAdmin ? {...WorkspacePermission.values} : const {}),
      ])
      ..viewerPermissions = (() => {...WorkspacePermission.values})
      ..policies.add(
        ValidationPolicy.defaults('ws-1', 'payment')
            .copyWith(adminsMayValidate: false, ownerMaySelfValidate: itself, sequential: sequential),
      );
    money = await seededMoney(matched: false, events: events);
    money.invoices.add(
      money.invoices.first.copyWith(id: 'open', number: 'P-1', totalCents: 10000, memberId: (to ?? _customer).id),
    );
    wireDecisionEffects(
      events,
      reservations: FakeReservationRepository(),
      workspaces: FakeWorkspaceRepository.withWorkspace(),
      money: money,
      now: money.clock,
    );
  }

  /// The invoice's page as [viewer] opens it.
  Future<void> openAs(WidgetTester tester, Member viewer) async {
    me = viewer;
    await tester.pumpWidget(const SizedBox());
    final session = TestSession();
    await pumpApp(
      tester,
      const InvoicePage(invoiceId: 'open'),
      size: const Size(800, 1600),
      overrides: [
        ...standardTestOverrides(
          money: money,
          events: events,
          workspace: FakeWorkspaceRepository.withWorkspace()
            ..myMember = viewer
            ..otherMembers.addAll([
              for (final m in [_recorder, _second, _clerk, _customer])
                if (m.id != viewer.id) m,
            ]),
        ),
        session.override,
      ],
    );
    session.follow(ProviderScope.containerOf(tester.element(find.byType(InvoicePage))));
    await tester.pumpAndSettle();
  }

  /// Records the whole amount from the page.
  Future<void> record(WidgetTester tester) async {
    await openAs(tester, _recorder);
    await tester.tap(_k('invoice-page-receive'));
    await tester.pumpAndSettle();
    await tester.tap(_k('invoice-payment-save'));
    await tester.pumpAndSettle();
  }

  /// That the page says the payment waits and offers neither a decision nor another payment.
  void expectWaits(String reason) {
    expect(find.text(_en.invoicePageNowApproval), findsWidgets, reason: reason);
    expect(_k('invoice-page-confirm'), findsNothing, reason: reason);
    expect(_k('invoice-page-receive'), findsNothing, reason: reason);
  }

  /// That the whole amount is matched to the invoice and the page asks for nothing more.
  void expectPaid() {
    expect(money.invoiceMatchesStore['open']?.paidCents, 10000);
    expect(find.text(_en.invoicePageNowApproval), findsNothing);
    expect(_k('invoice-page-confirm'), findsNothing);
    expect(_k('invoice-page-receive'), findsNothing, reason: 'nothing is due any more');
  }

  testWidgets("an owner's own invoice waits for a second person, who confirms it on the page, and it is paid",
      (tester) async {
    await business(to: _recorder);
    await record(tester);
    expect(find.text(_en.invoicePaymentWaits), findsOneWidget);
    expectWaits('who recorded it does not decide it');
    await openAs(tester, _clerk);
    expectWaits('the rule asks owners only');

    await openAs(tester, _second);
    expect(find.text(_en.invoicePageNowDeclared), findsWidgets);
    await tester.tap(_k('invoice-page-confirm'));
    await tester.pumpAndSettle();
    expectPaid();
  });

  testWidgets('a rule that lets owners validate their own: it is paid at once, nobody is asked', (tester) async {
    await business(to: _recorder, itself: true);
    await record(tester);
    expect(find.text(_en.invoicePaymentWaits), findsNothing);
    expectPaid();
  });

  testWidgets('one person after another: the owner waits for the other one', (tester) async {
    await business(to: _recorder, itself: true, sequential: true);
    await record(tester);
    expectWaits('somebody else can decide it');
    await openAs(tester, _second);
    expect(_k('invoice-page-confirm'), findsOneWidget);
  });

  testWidgets('a customer without a login: the page waits and asks nobody; decided in the requests, it is paid',
      (tester) async {
    await business();
    await record(tester);
    expectWaits('who recorded it does not decide it');
    await openAs(tester, _second);
    expectWaits('the second person decides it in the requests, not here');

    await events.respond(events.events.singleWhere((e) => e.isPending).id, accept: true);
    await openAs(tester, _second);
    expectPaid();
  });
}
