// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo says how much of a credit note is still to be paid back as the server does: on an invoice that was paid, on one
// nobody paid, after a refund of a part and of the whole, while a refund waits for its approval, for two credit notes on one
// invoice, for one of zero, in two currencies, and through an access to the invoices of a customer.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/demo_finances.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_freelancer_seed.dart' show demoKesslerLindnerId;
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DemoFixture fixture;

  setUp(() => fixture = DemoFixture.build(now: DateTime.utc(2026, 11, 2, 10))..becomePersona(DemoPersona.owner));

  /// Puts into [money] an invoice of 100.00 of the person [who], under the id [of].
  void invoice(DemoMoney money, String of, {String? who}) {
    final owner = who ?? fixture.actor.memberId;
    money.invoices.add(
      money.invoices
          .firstWhere((i) => i.memberId == owner && i.totalCents > 0 && i.creditOfInvoiceId == null)
          .copyWith(id: of, number: of, totalCents: 10000, issuedAt: DateTime.utc(2026, 10), voidedAt: null, settledByInvoiceId: null),
    );
  }

  /// Puts into [money] the credit note [id] of [cents] on invoice [of], issued on [day] of October.
  void credit(DemoMoney money, String id, String of, int cents, {int day = 5}) {
    final credited = money.invoices.singleWhere((i) => i.id == of);
    money.invoices.add(
      credited.copyWith(id: id, number: id, totalCents: -cents, creditOfInvoiceId: of, issuedAt: DateTime.utc(2026, 10, day)),
    );
  }

  /// Matches [cents] to document [id] of [money], as [resolution].
  void match(DemoMoney money, String id, int cents, MatchResolution resolution, {MatchStatus status = MatchStatus.confirmed}) {
    money.invoiceMatchesStore[id] = InvoiceMatch(
      invoiceId: id,
      paidCents: cents,
      resolution: resolution.wire,
      status: status.wire,
      matchedAt: DateTime.utc(2026, 10, 3),
      byName: 'Ada Lindqvist',
    );
  }

  /// The person's finances, narrowed to the documents [ids].
  FinanceOverview read(Set<String> ids) => demoFinanceOverview(fixture).where((i) => ids.contains(i.id));

  /// [overview] lists these documents as open and as settled, each with the amount it shows.
  void lists(FinanceOverview overview, {Map<String, int> open = const {}, Map<String, int> settled = const {}}) {
    expect({for (final i in overview.outstanding) i.id: i.shownCents}, open, reason: 'open');
    expect({for (final i in overview.paid) i.id: i.shownCents}, settled, reason: 'settled');
  }

  /// [overview] says that [owed] is to pay and [mine] is my credit.
  void sums(FinanceOverview overview, {Map<String, int> owed = const {}, Map<String, int> mine = const {}}) {
    expect(overview.owedByCurrency, owed, reason: 'to pay');
    expect(overview.inMyFavourByCurrency, mine, reason: 'my credit');
  }

  test('an invoice of 100.00 was paid, then credited by 20.00: 20.00 is to be paid back', () {
    invoice(fixture.money, 'inv');
    match(fixture.money, 'inv', 10000, MatchResolution.exact);
    credit(fixture.money, 'note', 'inv', 2000);

    final overview = read({'inv', 'note'});
    lists(overview, open: {'note': -2000}, settled: {'inv': 10000});
    sums(overview, mine: {'EUR': 2000});
    expect(overview.invoices.singleWhere((i) => i.id == 'inv').refundDueCents, isNull, reason: 'an invoice does not say it');
  });

  test('nobody paid it: 80.00 is to pay, and the credit note is settled and adds nothing', () {
    invoice(fixture.money, 'inv');
    credit(fixture.money, 'note', 'inv', 2000);

    final overview = read({'inv', 'note'});
    lists(overview, open: {'inv': 8000}, settled: {'note': -2000});
    sums(overview, owed: {'EUR': 8000});
  });

  test('paid back in part, then in full, and while a refund waits for its approval', () {
    invoice(fixture.money, 'inv');
    match(fixture.money, 'inv', 10000, MatchResolution.exact);
    credit(fixture.money, 'note', 'inv', 2000);

    match(fixture.money, 'note', 500, MatchResolution.refunded);
    lists(read({'note'}), open: {'note': -1500});
    sums(read({'note'}), mine: {'EUR': 1500});

    match(fixture.money, 'note', 2000, MatchResolution.refunded);
    lists(read({'note'}), settled: {'note': -2000});
    sums(read({'note'}));

    match(fixture.money, 'note', 2000, MatchResolution.refunded, status: MatchStatus.pending);
    lists(read({'note'}), open: {'note': -2000});
    sums(read({'note'}));
  });

  test('two credit notes on one invoice share what was paid beyond it, the older one first off the invoice', () {
    invoice(fixture.money, 'inv');
    credit(fixture.money, 'older', 'inv', 2000);
    credit(fixture.money, 'newer', 'inv', 3000, day: 6);

    match(fixture.money, 'inv', 10000, MatchResolution.exact);
    lists(read({'older', 'newer'}), open: {'older': -2000, 'newer': -3000});
    sums(read({'inv', 'older', 'newer'}), mine: {'EUR': 5000});

    match(fixture.money, 'inv', 8000, MatchResolution.underAccepted);
    lists(read({'older', 'newer'}), open: {'newer': -3000}, settled: {'older': -2000});
    sums(read({'inv', 'older', 'newer'}), mine: {'EUR': 3000});
  });

  test('a credit note of zero is settled', () {
    invoice(fixture.money, 'inv');
    match(fixture.money, 'inv', 10000, MatchResolution.exact);
    credit(fixture.money, 'zero', 'inv', 0);

    final overview = read({'zero'});
    lists(overview, settled: {'zero': 0});
    expect(overview.invoices.single.refundDueCents, 0);
  });

  test('two currencies are never added up', () {
    for (final (money, name, cents) in [(fixture.money, 'euro', 2000), (fixture.space(DemoSpaceKey.london).money, 'pounds', 4000)]) {
      invoice(money, name);
      match(money, name, 10000, MatchResolution.exact);
      credit(money, '$name-note', name, cents);
    }
    sums(read({'euro', 'euro-note', 'pounds', 'pounds-note'}), mine: {'EUR': 2000, 'GBP': 4000});
  });

  test('the holder of an access to the invoices of a customer reads the same', () {
    final money = fixture.space(DemoSpaceKey.freelancer).money;
    invoice(money, 'held', who: demoKesslerLindnerId);
    match(money, 'held', 10000, MatchResolution.exact);
    credit(money, 'held-note', 'held', 2000);

    final note = demoFinanceOverview(fixture).billed.singleWhere((i) => i.id == 'held-note');
    expect((note.billingOnly, note.isOpen, note.refundDueCents, note.shownCents), (true, true, 2000, -2000));
  });
}
