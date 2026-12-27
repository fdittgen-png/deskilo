// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4944 -- every Demo business proposes only the charges its members really
// have: the shop, the freelancer and the studio sell no places, so nobody there
// holds a subscription, and nobody (least of all the owner) owes anything just
// for being active. One genuine charge of one customer is what the overview,
// the wizard's review and the issued document all show, at its amount. The
// coworkings keep their subscriptions, and no month a seed leaves empty falls
// back on the test fake's canned statement in any space.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/money/demo_charge_fixture.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/providers/invoicing_overview_providers.dart';
import 'package:deskilo/features/money/providers/invoicing_wizard_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The businesses without places the issue names, each with the persona who
/// owns it in the Demo or keeps its books.
const _businesses = {
  DemoSpaceKey.shop: DemoPersona.member,
  DemoSpaceKey.freelancer: DemoPersona.member,
  DemoSpaceKey.studio: DemoPersona.owner,
  DemoSpaceKey.pilates: DemoPersona.member,
};

/// The month before the Demo's clock, and one two years ahead no seed reaches.
(String, String) _months(DemoMoney money) {
  final now = money.clock();
  final last = DateTime(now.year, now.month - 1);
  final ahead = DateTime(now.year + 2, now.month);
  return (yearMonth(last.year, last.month), yearMonth(ahead.year, ahead.month));
}

List<Member> _billable(DemoSpaceParts space) => [
  space.workspaces.myMember,
  ...space.workspaces.otherMembers,
].where((m) => m.status == MemberStatus.active && !m.isKiosk).toList();

/// The ledger rows of [memberId] in [period] an invoice line may come from.
Iterable<LedgerEntry> _ledgerOf(DemoMoney money, String memberId, String period) =>
    money.ledger.where((e) => e.memberId == memberId && e.period == period);

/// Whether the charge fixture gives [member] of [key] a subscription in [period].
bool _holds(DemoSpaceKey key, Member member, String period) => demoHoldsSubscription(
  key.id,
  period,
  subscriptionPct: member.subscriptionPct,
  joinedAt: member.joinedAt,
);

void main() {
  for (final MapEntry(key: key, value: persona) in _businesses.entries) {
    test('${key.label} proposes no line without a charge or a contract, and nothing for its owner', () async {
      final fixture = DemoFixture.build()..becomePersona(persona);
      final space = fixture.space(key);
      final (last, ahead) = _months(space.money);
      for (final period in [last, ahead]) {
        for (final member in _billable(space)) {
          final preview = await space.money.invoiceQueries.previewInvoice(
            workspaceId: key.id,
            memberId: member.id,
            period: period,
          );
          final rows = _ledgerOf(space.money, member.id, period).toList();
          for (final line in preview.lines) {
            expect(
              rows.any((e) => e.category.name == line.kind && e.amountCents == line.amountCents.abs()),
              isTrue,
              reason: '${key.label} $period ${member.id}: ${line.kind} ${line.amountCents} has no charge',
            );
          }
          if (member.isOwner) {
            expect(preview.lines, isEmpty, reason: '${key.label}: its owner owes nothing for being active');
          }
          expect(_holds(key, member, period), isFalse);
          final statement = await space.money.accountQueries.fetchStatement(member.id, period);
          expect((statement.feeCents, statement.overageCents), (0, 0), reason: '${key.label} ${member.id}');
        }
      }
    });

    test('${key.label}: one genuine charge of one customer is the overview\'s, the review\'s and the issued '
        'document\'s only line, at its amount', () async {
      final fixture = DemoFixture.build()..becomePersona(persona);
      // the studio stays out of every list until its link opens it (#3631)
      if (key == DemoSpaceKey.studio) fixture.revealStudio();
      if (key == DemoSpaceKey.pilates) fixture.revealPilates();
      final space = fixture.space(key);
      final (period, _) = _months(space.money);
      final customer = _billable(space).firstWhere((m) => !m.isOwner && m.id != persona.memberId);
      const amount = 4200;
      space.money.ledger.add(LedgerEntry(
        id: 'charge-4944',
        memberId: customer.id,
        kind: LedgerKind.charge,
        category: LedgerCategory.service,
        amountCents: amount,
        description: 'Delivery',
        period: period,
        createdAt: space.money.clock(),
      ));
      final container = ProviderContainer(overrides: demoOverrides(fixture))
        ..listen(currentWorkspaceProvider, (_, _) {});
      addTearDown(container.dispose);
      await container.read(currentWorkspaceProvider.future);
      container.read(activeWorkspaceIdProvider.notifier).activate(key.id);

      expect((await container.read(currentWorkspaceProvider.future))?.id, key.id);
      final overview = await container.read(invoicingOverviewProvider.future);
      expect(overview.period, period);
      expect(
        [for (final e in overview.toInvoice) (e.memberId, e.totalCents)],
        [(customer.id, amount)],
        reason: 'Invoice 1 member',
      );
      final review = await container.read(wizardPreviewsProvider(period).future);
      expect(
        {for (final e in review.bills.entries) if (e.value.lines.isNotEmpty) e.key: e.value.totalCents},
        {customer.id: amount},
      );

      final id = await space.money.invoiceCommands.createInvoice(
        workspaceId: key.id,
        memberId: customer.id,
        period: period,
      );
      final issued = space.money.invoices.singleWhere((i) => i.id == id);
      expect(issued.memberId, customer.id);
      expect([for (final l in issued.lines) (l.label, l.amountCents)], [('Delivery', amount)]);
      expect(issued.totalCents, amount);
    });
  }

  test('a month no seed reaches bills only real contracts in every Demo space, and the coworking keeps its '
      'subscriptions', () async {
    final fixture = DemoFixture.build();
    for (final key in DemoSpaceKey.values) {
      final space = fixture.space(key);
      final (last, ahead) = _months(space.money);
      for (final member in _billable(space)) {
        final preview = await space.money.invoiceQueries.previewInvoice(
          workspaceId: key.id,
          memberId: member.id,
          period: ahead,
        );
        final kinds = preview.lines.map((l) => l.kind).toSet();
        final why = '${key.label} $ahead ${member.id}: a contract, or nothing (no test statement, no overage)';
        expect(kinds.difference({'subscription'}), isEmpty, reason: why);
        if (!_holds(key, member, ahead)) expect(kinds, isEmpty, reason: why);
      }
      if (key == DemoSpaceKey.home) {
        for (final period in [last, ahead]) {
          final subscribed = [
            for (final m in _billable(space))
              if ((await space.money.invoiceQueries.previewInvoice(
                    workspaceId: key.id,
                    memberId: m.id,
                    period: period,
                  ))
                  .lines
                  .any((l) => l.kind == 'subscription' && l.amountCents > 0))
                m.id,
          ];
          expect(subscribed, isNotEmpty, reason: 'Atelier du Marché keeps its subscriptions in $period');
        }
      }
    }
    expect(fixture.validateAllSpaces(), isEmpty, reason: 'every space computes its own statements');
  });
}
