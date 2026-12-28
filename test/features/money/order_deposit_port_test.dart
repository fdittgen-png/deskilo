// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The deposits asked of an order go through a port of their own, so that another store than the server can answer them;
// the port of the quotes' deposits is not asked.
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Notes the documents it is asked for and refuses each, as for a document whose state does not allow a deposit.
class _RefusingPort implements QuoteDepositPort {
  final asked = <String>[];

  @override
  Future<QuoteConversionPrep> prepare(
    String workspaceId,
    String quoteId, {
    required DepositAsk ask,
    required DateTime dueOn,
  }) async {
    asked.add('prepare $quoteId');
    throw const QuoteRefusal(QuoteRefusalKind.state);
  }

  @override
  Future<QuoteConverted> issue(
    String workspaceId,
    String quoteId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  }) async {
    asked.add('issue $quoteId');
    throw const QuoteRefusal(QuoteRefusalKind.state);
  }
}

void main() {
  test('a deposit asked of an order goes through the port of the orders, and its refusal comes back typed', () async {
    final ofOrders = _RefusingPort();
    final ofQuotes = _RefusingPort();
    final container = ProviderContainer(
      overrides: [
        customerOrderRepositoryProvider.overrideWithValue(
          FakeCustomerOrderRepository(clock: () => DateTime(2026, 12, 27)),
        ),
        orderDepositPortProvider.overrideWithValue(ofOrders),
        quoteDepositPortProvider.overrideWithValue(ofQuotes),
      ],
    );
    addTearDown(container.dispose);
    final commands = container.read(orderDepositCommandProvider);

    final prepared = await commands.prepare('w', 'o-1', ask: const DepositShare(30), dueOn: DateTime(2027));
    final issued = await commands.issue('w', 'o-1', draftRevision: 1, requestId: 'r-1');

    expect(prepared, isA<CommandRefused<QuoteConversionPrep>>());
    expect(issued, isA<CommandRefused<QuoteConverted>>());
    expect(ofOrders.asked, ['prepare o-1', 'issue o-1']);
    expect(ofQuotes.asked, isEmpty);
  });
}
