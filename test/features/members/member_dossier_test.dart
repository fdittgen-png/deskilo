// SPDX-License-Identifier: AGPL-3.0-or-later
//
// THE MEMBER DOSSIER (#704): a profile that answers the questions asked
// about a person where the person is — including the money ones, which
// used to live a hub and a search away.
//
// What is worth testing is the AUDIENCE. The same sheet shows three
// different things to three viewers, and the interesting cases are the
// ones where it must show LESS: a plain member looking at a colleague
// must not learn what that colleague owes.
import 'dart:io';

import 'package:deskilo/features/members/presentation/widgets/member_contact_card.dart';
import 'package:deskilo/features/members/presentation/widgets/member_money_card.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

Member _member({
  String id = 'member-2',
  String userId = 'user-2',
  bool isAdmin = false,
  MemberOrigin origin = MemberOrigin.unknown,
}) =>
    Member(
      id: id,
      workspaceId: 'ws-1',
      userId: userId,
      isAdmin: isAdmin,
      isOwner: false,
      status: MemberStatus.active,
      subscriptionPct: 50,
      origin: origin,
    );

Invoice _invoice({required String id, required String number}) => Invoice(
      id: id,
      workspaceId: 'ws-1',
      memberId: 'member-2',
      number: number,
      issuedAt: DateTime.utc(2026, 7, 31),
      title: 'July',
      lines: const [],
      totalCents: 12000,
      currency: 'EUR',
      memberName: 'Ana',
      memberAddress: '',
      workspaceName: 'DesKilo',
      workspaceAddress: '',
      issuerName: 'Flo',
      signature: '',
    );

Future<void> _pump(
  WidgetTester tester, {
  required bool viewerIsAdmin,
  bool isSelf = false,
  MemberOrigin origin = MemberOrigin.unknown,
  bool originFeature = false,
}) async {
  // Seeded through the fake's OWN stores, so the account is computed
  // the way member_account computes it rather than asserted into
  // existence.
  final money = DemoMoney()
    ..invoices.add(_invoice(id: 'inv-1', number: 'F-2026-07'))
    ..ledger.add(
      LedgerEntry(
        id: 'l-1',
        memberId: 'member-2',
        kind: LedgerKind.credit,
        category: LedgerCategory.payment,
        amountCents: -4000,
        description: 'Bank transfer',
        period: '2026-07',
        createdAt: DateTime.utc(2026, 7, 20),
      ),
    );
  final workspace = FakeWorkspaceRepository.withWorkspace(
    featureFlags: {
      if (originFeature) ...{
        'membersDirectory': true,
        'memberOrigin': true,
      },
    },
  )
    ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana'}
    ..memberEmails = {'member-2': 'ana@example.com'};
  if (!viewerIsAdmin) {
    workspace.myMember =
        workspace.myMember.copyWith(isAdmin: false, isOwner: false);
  }
  await pumpApp(tester, Scaffold(
          body: SingleChildScrollView(
            child: Column(children: [
              MemberContactCard(
                member: _member(origin: origin),
                isSelf: isSelf,
              ),
              MemberMoneyCard(memberId: 'member-2', isSelf: isSelf),
            ]),
          ),
        ), overrides: standardTestOverrides(money: money, workspace: workspace));
  await tester.pumpAndSettle();
}

void main() {
  _originTests();

  testWidgets('an admin sees where the member stands, in one place',
      (tester) async {
    await _pump(tester, viewerIsAdmin: true);

    // The position, the document behind it, and the money already in.
    expect(find.byKey(const ValueKey('member-money')), findsOneWidget);
    expect(find.byKey(const ValueKey('member-invoice-inv-1')), findsOneWidget);
    expect(find.text('F-2026-07'), findsWidgets);
    expect(find.textContaining('Bank transfer'), findsOneWidget);
    // The e-mail, which is an admin surface everywhere else too.
    expect(find.text('ana@example.com'), findsOneWidget);
  });

  testWidgets('a plain member sees a colleague, not their finances',
      (tester) async {
    await _pump(tester, viewerIsAdmin: false);

    // Nothing about the money — not an empty card, not a zero: nothing.
    expect(find.byKey(const ValueKey('member-money')), findsNothing);
    expect(find.text('F-2026-07'), findsNothing);
    expect(find.textContaining('Bank transfer'), findsNothing);
    // And no e-mail: member-to-member contact stays the opt-in number.
    expect(find.text('ana@example.com'), findsNothing);
  });

  testWidgets('your own money is yours to see, admin or not', (tester) async {
    await _pump(tester, viewerIsAdmin: false, isSelf: true);

    expect(find.byKey(const ValueKey('member-money')), findsOneWidget);
    expect(find.byKey(const ValueKey('member-invoice-inv-1')), findsOneWidget);
  });

  testWidgets('a failed read SAYS so — it does not pose as "nothing owed"',
      (tester) async {
    // A refused RPC or a dead network used to leave every value null,
    // and the card simply vanished: indistinguishable from a member
    // with no money history, which is the one conclusion an admin must
    // not draw from a network blip.
    final money = DemoMoney()
      ..accountFailure = Exception('not your account');
    final workspace = FakeWorkspaceRepository.withWorkspace();
    await pumpApp(tester, const Scaffold(
            body: MemberMoneyCard(memberId: 'member-2', isSelf: true),
          ), overrides: standardTestOverrides(money: money, workspace: workspace));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('member-money-error')), findsOneWidget);
    expect(find.byKey(const ValueKey('member-money-settled')), findsNothing);
  });

  group('the running month reads in words', () {
    /// Pumps the card over a month of [share] percent with [balance] and
    /// [granted] half-days, in a window [width] wide.
    Future<void> pumpMonth(
      WidgetTester tester, {
      int share = 100,
      int balance = 0,
      int granted = 0,
      double width = 390,
    }) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final money = DemoMoney()
        ..invoices.add(_invoice(id: 'inv-1', number: 'F-2026-07'));
      await pumpApp(tester, const Scaffold(
              body: SingleChildScrollView(
                child: MemberMoneyCard(memberId: 'member-2', isSelf: true),
              ),
            ), overrides: [
        ...standardTestOverrides(money: money),
        memberStatementProvider('member-2', currentPeriod(kTestNow))
            .overrideWith((ref) async => Statement(
                  period: currentPeriod(kTestNow),
                  subscriptionPct: share,
                  feeCents: 0,
                  includedHalfDays: share == 0 ? 0 : 46,
                  openDays: 23,
                  usedHalfDays: 0,
                  extraHalfDays: 0,
                  overageCents: 0,
                  creditsCents: 0,
                  balanceCents: balance,
                  grantedHalfDays: granted,
                )),
      ]);
      await tester.pumpAndSettle();
    }

    final halfDays = find.byKey(const ValueKey('member-month-half-days'));
    final balanceLine = find.byKey(const ValueKey('member-month-balance'));

    for (final (balance, words) in [
      (-10000, '€100.00 to pay'),
      (0, 'Nothing to pay'),
      (1250, '€12.50 in credit'),
    ]) {
      testWidgets('a balance of $balance is "$words"', (tester) async {
        await pumpMonth(tester, balance: balance);
        expect(tester.widget<Text>(halfDays).data, '0 of 46 half-days used');
        expect(tester.widget<Text>(balanceLine).data, words);
      });
    }

    testWidgets('without a plan there are no half-days to speak of',
        (tester) async {
      await pumpMonth(tester, share: 0);
      expect(halfDays, findsNothing);
      expect(tester.widget<Text>(balanceLine).data, 'Nothing to pay');
    });

    testWidgets('a single half-day granted without a plan is one',
        (tester) async {
      await pumpMonth(tester, share: 0, granted: 1);
      expect(tester.widget<Text>(halfDays).data, '0 of 1 half-day used');
    });

    testWidgets('one line each on a phone, two columns from 768',
        (tester) async {
      await pumpMonth(tester, balance: -10000);
      expect(tester.getTopLeft(balanceLine).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(halfDays).dy));
      expect(tester.getTopLeft(balanceLine).dx, tester.getTopLeft(halfDays).dx);

      await pumpMonth(tester, balance: -10000, width: 768);
      expect(tester.getTopLeft(balanceLine).dy, tester.getTopLeft(halfDays).dy);
      expect(tester.getTopLeft(balanceLine).dx,
          greaterThan(tester.getTopRight(halfDays).dx));
    });
  });

  group('the server applies the SAME rule (#709)', () {
    // The card's gate is a courtesy. What makes it safe to hide a
    // revoked permission's data is that the server refuses the read
    // too — with the same permission, not with a different rule.
    final sql = File('supabase/migrations/0131_finance_permission_gates.sql')
        .readAsStringSync();

    test('one helper, self or viewFinances or issueInvoices', () {
      expect(sql, contains('function public.may_view_member_finances'));
      expect(sql, contains("has_permission(m.workspace_id, 'viewFinances')"));
      expect(sql, contains("has_permission(m.workspace_id, 'issueInvoices')"));
      expect(sql, contains('m.user_id = auth.uid()'));
    });

    test('both RPCs and both row policies ask it', () {
      expect(sql, contains("'public.member_account(uuid)'::regprocedure"));
      expect(sql, contains("'public.member_statement(uuid, text)'::regprocedure"));
      expect(sql, contains('alter policy ledger_select on public.ledger_entries'));
      expect(sql, contains('alter policy invoices_select on public.invoices'));
      // A drifted body fails LOUDLY rather than keeping the old guard.
      expect(sql, contains('guard not found — body drifted'));
    });

    test('e-mail follows manageMembers, as the client already does', () {
      expect(sql, contains("has_permission(p_workspace_id, 'manageMembers')"));
    });

    test('the card gates on exactly the permissions the helper names', () {
      final card = File('lib/features/members/presentation/widgets/'
              'member_money_card.dart')
          .readAsStringSync();
      expect(card, contains('WorkspacePermission.viewFinances'));
      expect(card, contains('WorkspacePermission.issueInvoices'));
    });
  });

  testWidgets('a settled member gets a sentence, not three zeroes',
      (tester) async {
    // Nothing seeded at all: no invoice, no ledger movement.
    final money = DemoMoney();
    final workspace = FakeWorkspaceRepository.withWorkspace();
    await pumpApp(tester, const Scaffold(
            body: MemberMoneyCard(memberId: 'member-2', isSelf: true),
          ), overrides: standardTestOverrides(money: money, workspace: workspace));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('member-money-settled')), findsOneWidget);
  });
}

// #1110 — how the membership began, on the same card and to the same
// audience as the other membership facts.
//
// The interesting cases are the ones where it must say NOTHING: the
// feature off, a viewer who administers nothing, and an origin this
// build does not recognise.
void _originTests() {
  testWidgets('an admin sees how the membership began', (tester) async {
    await _pump(
      tester,
      viewerIsAdmin: true,
      origin: MemberOrigin.delegated,
      originFeature: true,
    );
    expect(find.text('Profile created by an admin'), findsOneWidget);
  });

  testWidgets('the member sees it on their own profile', (tester) async {
    await _pump(
      tester,
      viewerIsAdmin: false,
      isSelf: true,
      origin: MemberOrigin.founder,
      originFeature: true,
    );
    expect(find.text('Founded this space'), findsOneWidget);
  });

  testWidgets('a colleague who administers nothing does not', (tester) async {
    await _pump(
      tester,
      viewerIsAdmin: false,
      origin: MemberOrigin.invited,
      originFeature: true,
    );
    expect(find.text('Joined by invitation'), findsNothing);
  });

  testWidgets('with the feature off, nobody sees it', (tester) async {
    await _pump(
      tester,
      viewerIsAdmin: true,
      origin: MemberOrigin.founder,
    );
    expect(find.text('Founded this space'), findsNothing);
  });

  testWidgets('an origin this build does not know shows nothing',
      (tester) async {
    // The #1088 rule: a value a newer server sends must not put a
    // question mark on a real person's profile. `fromDb` maps it to
    // unknown and the row is simply absent.
    expect(MemberOrigin.fromDb('walked_in'), MemberOrigin.unknown);
    expect(MemberOrigin.fromDb(null), MemberOrigin.unknown);
    await _pump(
      tester,
      viewerIsAdmin: true,
      originFeature: true,
    );
    expect(find.byIcon(Icons.help_outline), findsNothing);
  });
}
