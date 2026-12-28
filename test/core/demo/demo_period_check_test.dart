// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's check of a period, from its own rows: the month before last was sent and adds up; the month after it holds
// the late credit note and was not sent yet. What is owed at the end of a month is owed at the start of the next.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/money/demo_period_check.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_pick.dart';
import 'package:deskilo/features/money/domain/period_check.dart';
import 'package:deskilo/features/money/providers/period_check_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The check of the month [months] before that of [now], in the space [key], after [arrange] changed its money.
Future<PeriodCheck> _check(
  DateTime now, {
  required int months,
  DemoSpaceKey key = DemoSpaceKey.home,
  void Function(DemoMoney money)? arrange,
}) async {
  final fixture = DemoFixture.build(now: now);
  final space = fixture.space(key);
  arrange?.call(space.money);
  final stores = fixture.stores.at(key);
  final workspace = space.workspaces.workspaces.first;
  final sites = await space.workspaces.fetchSites(workspace.id);
  return DemoPeriodCheckReader(
    space: space,
    books: stores.books,
    periods: stores.periods,
    now: () => now,
  ).read(
    workspace.id,
    sites.firstOrNull?.id ?? 'no-site',
    DateTime(now.year, now.month - months),
    DateTime(now.year, now.month - months + 1, 0),
  );
}

void main() {
  final now = DateTime(2026, 6, 17, 10);

  test("inside the Demo the app's own reader answers from its rows", () async {
    final fixture = DemoFixture.build(now: now);
    final container = ProviderContainer(overrides: demoOverrides(fixture));
    addTearDown(container.dispose);
    final workspace = fixture
        .space(DemoSpaceKey.home)
        .workspaces
        .workspaces
        .first;
    final sites = await fixture
        .space(DemoSpaceKey.home)
        .workspaces
        .fetchSites(workspace.id);
    final month = await container
        .read(periodCheckReaderProvider)
        .read(
          workspace.id,
          sites.first.id,
          DateTime(2026, 4),
          DateTime(2026, 4, 30),
        );
    expect(month.digest, (await _check(now, months: 2)).digest);
    expect(month.verdict, PeriodCheckVerdict.clean);
  });

  test('the month before last adds up in every part', () async {
    final month = await _check(now, months: 2);
    expect(
      {for (final s in month.sections) s.part: s.state},
      {for (final p in PeriodCheckPart.values) p: PeriodCheckState.clean},
      reason: '${month.answer}',
    );
    expect(month.verdict, PeriodCheckVerdict.clean);
    final eur = month.section(PeriodCheckPart.receivables).currencies.single;
    expect(eur.currency, 'EUR');
    expect(eur.owed.closingCents, greaterThan(0));
  });

  test('a payment of a sent month that is entered today is not in its file', () async {
    late String invoice;
    final month = await _check(
      now,
      months: 2,
      arrange: (money) {
        final paid = money.invoiceMatchesStore.values.firstWhere(
          (m) => !m.pending && m.matchedAt.year == 2026 && m.matchedAt.month == 4 && money.ledger.any((e) => e.id == m.paymentLedgerId),
        );
        invoice = paid.invoiceId;
        final at = money.ledger.indexWhere((e) => e.id == paid.paymentLedgerId);
        money.ledger[at] = money.ledger[at].copyWith(createdAt: now);
      },
    );
    final exports = month.section(PeriodCheckPart.exports);
    expect(exports.differences.map((d) => (d.documentId, d.reason)), [(invoice, PeriodCheckReason.changedAfterExport)]);
  });

  test(
    'last month holds the late credit note, which nobody has sent',
    () async {
      final month = await _check(now, months: 1);
      expect(month.verdict, PeriodCheckVerdict.differences);
      final receivables = month.section(PeriodCheckPart.receivables);
      expect(receivables.state, PeriodCheckState.clean);
      expect(
        receivables.currencies.single.owed.movements
            .singleWhere((m) => m.move == PeriodCheckMove.credited)
            .cents,
        -2000,
      );
      final exports = month.section(PeriodCheckPart.exports);
      expect(
        exports.differences.map((d) => d.documentId),
        contains('demo-credit-ada'),
      );
      expect(exports.differences.map((d) => d.reason).toSet(), {
        PeriodCheckReason.neverExported,
      });
      expect(
        month.differenceCount,
        exports.differences.length,
        reason: 'nothing else is wrong with it: ${month.answer}',
      );
    },
  );

  test('a credit note paid back in parts counts part by part, each in its month', () async {
    void inParts(DemoMoney money) {
      CreditNoteRefund part(int cents, DateTime at) => CreditNoteRefund(
        invoiceId: 'demo-credit-ada',
        amountCents: cents,
        paidAt: at,
        recordedAt: at,
        way: RefundWay.cash,
      );
      final last = DateTime(2026, 6, 10, 9);
      money.creditNoteRefundsStore['demo-credit-ada'] = [
        part(500, DateTime(2026, 5, 31, 9)),
        part(700, last),
      ];
      money.invoiceMatchesStore['demo-credit-ada'] = InvoiceMatch(
        invoiceId: 'demo-credit-ada',
        paidCents: 1200,
        resolution: MatchResolution.refunded.wire,
        matchedAt: last,
      );
    }

    final may = await _check(now, months: 1, arrange: inParts);
    final june = await _check(now, months: 0, arrange: inParts);
    PeriodCheckSection owed(PeriodCheck month) => month.section(PeriodCheckPart.receivables);
    int paidBack(PeriodCheck month) => owed(month).currencies.single.owed.movements
        .singleWhere((m) => m.move == PeriodCheckMove.refunded)
        .cents;
    expect((paidBack(may), paidBack(june)), (500, 700));
    expect((owed(may).state, owed(june).state), (PeriodCheckState.clean, PeriodCheckState.clean));
    expect(owed(june).currencies.single.owed.openingCents, owed(may).currencies.single.owed.closingCents);
  });

  test('the book holds each payment of an invoice in the month of its own day', () async {
    final fixture = DemoFixture.build(now: now);
    final space = fixture.space(DemoSpaceKey.home);
    final money = space.money;
    final (id, match) = [
      for (final e in money.invoiceMatchesStore.entries)
        if (!e.value.pending &&
            e.value.writeoffAt == null &&
            money.invoiceMatchPaymentsStore[e.key] == null &&
            money.invoices.any((i) => i.id == e.key && !i.isVoided && i.totalCents == e.value.paidCents))
          (e.key, e.value),
    ].first;
    final first = match.copyWith(paidCents: 1000, matchedAt: DateTime(2026, 4, 20, 12));
    final last = match.copyWith(paidCents: match.paidCents - 1000, matchedAt: DateTime(2026, 5, 6, 12));
    money.invoiceMatchesStore[id] = last.copyWith(paidCents: match.paidCents);
    money.invoiceMatchPaymentsStore[id] = [first, last];

    final workspace = space.workspaces.workspaces.first;
    final sites = await space.workspaces.fetchSites(workspace.id);
    Future<List<int>> received(int month) async {
      final book = await fixture.stores
          .at(DemoSpaceKey.home)
          .books
          .fetchPostings(workspace.id, sites.first.id, DateTime(2026, month), DateTime(2026, month + 1, 0, 23, 59, 59));
      return [
        for (final p in book.postings)
          if (p.documentId == id && p.kind == PostingKind.receipt)
            p.lines.fold(0, (sum, l) => sum + l.debit.minor),
      ];
    }

    expect(await received(4), [1000]);
    expect(await received(5), [match.paidCents - 1000]);
    expect(await received(6), isEmpty);
  });

  test('the end of a month is the start of the next, in every space', () async {
    for (final key in DemoSpaceKey.values) {
      PeriodCheck? before;
      for (var months = 4; months >= 0; months--) {
        final month = await _check(now, months: months, key: key);
        final part = month.section(PeriodCheckPart.receivables);
        expect(
          part.differences,
          isEmpty,
          reason: '$key, $months months ago: ${month.answer}',
        );
        for (final c
            in before?.section(PeriodCheckPart.receivables).currencies ??
                const <PeriodCheckCurrency>[]) {
          final next = part.currencies.singleWhere(
            (n) => n.currency == c.currency,
          );
          expect(next.owed.openingCents, c.owed.closingCents);
          expect(next.unspent?.openingCents, c.unspent?.closingCents);
        }
        before = month;
      }
    }
  });

  test(
    'the same question has the same digest, another month another',
    () async {
      final once = await _check(now, months: 1);
      expect((await _check(now, months: 1)).digest, once.digest);
      expect((await _check(now, months: 2)).digest, isNot(once.digest));
    },
  );

  test('the two months tell the same story on any day of the year', () async {
    for (final day in [
      DateTime(2026, 2, 2, 9),
      DateTime(2026, 3, 1, 9),
      DateTime(2026, 4, 30, 9),
      DateTime(2026, 12, 31, 9),
    ]) {
      expect(
        (await _check(day, months: 2)).verdict,
        PeriodCheckVerdict.clean,
        reason: '$day',
      );
      expect(
        (await _check(day, months: 1))
            .section(PeriodCheckPart.exports)
            .differences
            .map((d) => d.documentId),
        contains('demo-credit-ada'),
        reason: '$day',
      );
    }
  });
}
