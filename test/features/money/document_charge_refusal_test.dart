// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A delivery charge a person typed where the charges are stopped: the refusal of the server reaches an order and a
// quote as an incomplete document, and the words name the line and the level that stops the charges.
import 'package:deskilo/features/money/data/supabase_customer_order_repository.dart';
import 'package:deskilo/features/money/data/supabase_customer_quote_repository.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/standalone_missing.dart';
import 'package:deskilo/features/money/presentation/orders/order_text.dart';
import 'package:deskilo/features/money/presentation/quotes/quote_text.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _en = AppLocalizationsEn();

/// A server that refuses every command with DKQ17 and [detail].
SupabaseClient _refusing(String detail) => SupabaseClient(
  'http://localhost',
  'anon',
  httpClient: MockClient(
    (request) async => http.Response(
      '{"code":"DKQ17","message":"refused","details":"$detail","hint":null}',
      400,
      request: request,
      headers: {'content-type': 'application/json'},
    ),
  ),
);

void main() {
  test('an order and a quote say which line has the charge and which level stops it', () async {
    final server = _refusing('line_2_charge:customer');
    await expectLater(
      SupabaseCustomerOrderRepository(server).confirm('w', 'o', revision: 1, version: 1),
      throwsA(
        isA<OrderRefusal>()
            .having((r) => r.kind, 'kind', OrderRefusalKind.incomplete)
            .having((r) => orderRefusalText(_en, r), 'words', contains('line 2: delivery charges are stopped (customer)')),
      ),
    );
    await expectLater(
      SupabaseCustomerQuoteRepository(server).send('w', 'q', revision: 1, version: 1),
      throwsA(
        isA<QuoteRefusal>()
            .having((r) => r.kind, 'kind', QuoteRefusalKind.incomplete)
            .having((r) => quoteRefusalText(_en, r), 'words', contains('line 2: delivery charges are stopped (customer)')),
      ),
    );
  });

  test('a charge while the feature is off says that the charges are switched off', () {
    expect(
      orderRefusalText(_en, const OrderRefusal(OrderRefusalKind.incomplete, missing: ['line_1_charge:feature'])),
      contains('line 1: delivery charges are switched off'),
    );
  });

  test('a level this app does not know is named by the word of the server', () {
    expect(
      orderRefusalText(_en, const OrderRefusal(OrderRefusalKind.incomplete, missing: ['line_1_charge:region'])),
      contains('unknown level: region'),
    );
  });

  test('only a stopped charge is read as one', () {
    expect(stoppedCharge('line_2_charge:group'), (position: '2', source: 'group'));
    expect(stoppedCharge('line_2_charge'), isNull);
    expect(stoppedCharge('line_2_quantity'), isNull);
  });
}
