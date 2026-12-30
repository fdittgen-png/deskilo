// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo shop sold by card on a weekend, 420.00 and 310.00, and the bank paid 725.63 on the Monday: the till, the books,
// the statement and the check of the month say the same before the days are matched, after it, and once it is taken back.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_pick.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/expense_category_providers.dart';
import 'package:deskilo/features/money/providers/period_check_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// A Thursday: the Saturday before it is the 13th, the weekend the bank paid the 6th and 7th.
  final now = DateTime(2026, 6, 18, 10);
  late DemoFixture fixture;
  late ProviderContainer container;

  setUp(() async {
    fixture = DemoFixture.build(now: now)..becomePersona(DemoPersona.owner);
    container = ProviderContainer(overrides: demoOverrides(fixture));
    addTearDown(container.dispose);
    // the rights are held as the app holds them: they are empty until the member is read
    container.listen(myPermissionsProvider, (_, _) {});
    await container.read(myMemberProvider.future);
    await pumpEventQueue();
  });

  /// The Monday's movement as the bank page reads it.
  Future<StoredBankLine> payout() async {
    final bank = container.read(bankStatementRepositoryProvider);
    for (final s in await bank.fetchStatements('ws-1')) {
      for (final l in await bank.fetchLines(s.id)) {
        if (l.remittance == 'CARD TERMINAL') return l;
      }
    }
    fail('the statement holds no payout of the terminal');
  }

  /// What the books of June hold on the account of [role], debit above zero, in entries of [kind] or of all.
  Future<int> holds(BookRole role, {PostingKind? kind}) async {
    final books = fixture.stores.at(DemoSpaceKey.home).books;
    final june = await books.fetchPostings(
      DemoSpaceKey.home.id, books.profiles.first.issuerSiteId, DateTime(2026, 6), DateTime(2026, 6, 30),
    );
    expect(june.blockers, isEmpty);
    expect(june.postings.every((p) => p.balanced), isTrue);
    return june.postings
        .where((p) => kind == null || p.kind == kind)
        .expand((p) => p.lines)
        .where((l) => l.role == role)
        .fold<int>(0, (sum, l) => sum + l.debit.minor - l.credit.minor);
  }

  /// What the check of June says of card sales the bank has not paid.
  Future<Map<String, Object?>?> unpaid() async {
    final space = fixture.space(DemoSpaceKey.home);
    final check = await container.read(periodCheckReaderProvider).read(
      'ws-1', (await space.workspaces.fetchSites('ws-1')).first.id, DateTime(2026, 6), DateTime(2026, 6, 30),
    );
    final postings = check.answer['postings']! as Map<String, Object?>;
    return (postings['differences']! as List)
        .cast<Map<String, Object?>>()
        .where((d) => d['reason'] == 'till_cards_unpaid')
        .firstOrNull;
  }

  Future<String> charges() async => [
    for (final c in await container.read(expenseCategoryRepositoryProvider).categories('ws-1'))
      if (c.code == 'bank_charges') c.id,
  ].single;

  test('three closed days with card sales wait, the weekend is what the Monday paid and the charge', () async {
    final line = await payout();
    expect((line.amountCents, line.valueDate, line.status), (72563, DateTime.utc(2026, 6, 8), BankLineStatus.open));
    expect(
      [for (final d in line.tillMoney.cards.candidates) (d.dayText, d.cents)],
      [('2026-06-06', 42000), ('2026-06-07', 31000)],
      reason: 'the Saturday after the movement is not offered to it',
    );
    final later = fixture.space(DemoSpaceKey.home).money.till()!.cardsOpen(const []);
    expect([for (final d in later) d.cents], [42000, 31000, 3620]);
    expect(await holds(BookRole.cardReceipts), 42000 + 31000 + 3620);
    final waits = (await unpaid())!;
    expect((waits['day'], waits['last_day'], waits['count'], waits['total_cents']), ('2026-06-06', '2026-06-07', 2, 73000));
  });

  test('matched less the charge, then taken back: the books, the check and the statement follow', () async {
    expect(await charges(), isNotEmpty);
    final bank = container.read(bankStatementRepositoryProvider);
    final open = await payout();
    final sold = await holds(BookRole.revenueGoods) + await holds(BookRole.revenue);
    final cost = await holds(BookRole.bank, kind: PostingKind.bankCost);

    await bank.matchTillCards(
      open.id, days: open.tillMoney.cards.candidates, feeCents: 437, restOpen: false, requestId: 'pay',
    );
    final paid = await payout();
    expect((paid.status, paid.tillMoney.cards.paidCents, paid.booked.feeCents), (BankLineStatus.matched, 73000, 437));
    expect(await holds(BookRole.cardReceipts), 3620, reason: 'one day is still to come');
    expect(await holds(BookRole.bank, kind: PostingKind.tillCards), 73000);
    expect(await holds(BookRole.bank, kind: PostingKind.bankCost) - cost, -437);
    expect(await holds(BookRole.revenueGoods) + await holds(BookRole.revenue), sold, reason: 'nothing is sold twice');
    expect(await unpaid(), isNull);

    await bank.unmatchTillCards(open.id, reason: 'the other weekend', requestId: 'back');
    expect((await payout()).tillMoney.cards.candidates, hasLength(2));
    expect(await holds(BookRole.cardReceipts), 42000 + 31000 + 3620);
    expect(await holds(BookRole.bank, kind: PostingKind.tillCards), 0);
    expect(await holds(BookRole.bank, kind: PostingKind.bankCost), cost);
    expect((await unpaid())!['total_cents'], 73000);
  });
}
