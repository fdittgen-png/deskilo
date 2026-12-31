// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;

import '../../../../features/money/domain/small_business_paid.dart';
import '../book_profile_repository.dart' show demoDayOf, demoTaxReference;
import '../demo_money.dart';
import 'demo_book_matches.dart';

/// The turnover of a Demo business for the limit for small businesses: its invoices and its till, by the server's rule.
class DemoSmallBusinessTurnover implements SmallBusinessTurnoverReader {
  DemoSmallBusinessTurnover._(this._money);

  /// The one reader of [money], so that what was confirmed stays confirmed while the Demo runs.
  factory DemoSmallBusinessTurnover.of(DemoMoney money) => _byMoney[money] ??= DemoSmallBusinessTurnover._(money);

  static final _byMoney = Expando<DemoSmallBusinessTurnover>('demo small business turnover');

  final DemoMoney _money;

  /// The limits confirmed, by year.
  final _told = <(int, String)>{};

  @override
  Future<SmallBusinessTurnover?> read(SmallBusinessAsk ask) async {
    final today = demoDayOf(_money.clock());
    final asOf = isoDay(ask.year == today.year ? today : DateTime(ask.year, 12, 31));
    final books = demoBooksOf(_money);
    return smallBusinessTurnoverOfBooks(
      ask: ask,
      books: (
        invoices: books.invoices,
        matches: books.matches,
        instalments: books.instalments,
        givenUp: invoicesGivenUp(_money.invoices, demoBookMatches(_money)),
        dueBy: (i) => declaredBasisOf(i, _money.vatReturnBasis, reference: demoTaxReference()).rule,
      ),
      till: [
        if (_money.till() case final till?)
          for (final r in till.soldNet)
            (
              at: r.at,
              day: r.day,
              till: true,
              kind: r.sale ? 'receipt' : 'correction',
              number: r.number,
              currency: r.currency,
              goods: r.goods,
              services: r.services,
              unsaid: 0,
            ),
      ],
      asOf: asOf,
      dayOf: demoDayOf,
      told: {for (final (year, key) in _told) if (year == ask.year) key},
    );
  }

  @override
  Future<void> tellTill(SmallBusinessAsk ask, String limitKey) async => _told.add((ask.year, limitKey));
}
