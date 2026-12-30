// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The till as the app wires it tells the signing service of an emptied basket only where that has a meaning: a basket
// whose draft started a transaction is always cancelled, and any other one where the close of the till would sweep. A
// basket emptied in France makes no call, one in Germany is cancelled, also after its signing was switched off. A
// business the app has not read, could not read, or that is not the one of the till, is asked for.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/app/till_wiring.dart';
import 'package:deskilo/features/money/data/supabase_counter_till.dart' show tseFunction;
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/till_sale_cancel.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _ws = '00000000-0000-4000-8000-000000000101';
const _receipt = '00000000-0000-4000-8000-000000000301';

/// The business [id] of [country], its German signing off unless [signing].
Workspace _business(String country, {String id = _ws, bool signing = false}) => Workspace(
  id: id,
  name: 'Hof',
  countryCode: country,
  currencyCode: 'EUR',
  timezone: 'Europe/Berlin',
  inviteCode: 'X',
  featureFlags: {WorkspaceFeature.counterTseDe.name: signing},
);

/// Prices a basket at the till the app wires for the first of [businesses], lets the app read the last of them, empties
/// the basket, and answers what the signing service was asked. The draft names a transaction where [signed].
Future<List<Object?>> _askedForEmptied(
  List<FutureOr<Workspace?> Function()> businesses, {
  bool signed = false,
  bool read = true,
  int status = 200,
}) async {
  final asked = <Object?>[];
  final client = SupabaseClient(
    'https://dev.invalid',
    'test-public-key',
    httpClient: MockClient((r) async {
      final signing = r.url.path.endsWith('/functions/v1/$tseFunction');
      if (signing) asked.add(jsonDecode(r.body));
      final body = signing
          ? {'state': 'requested'}
          : {
              'receipt_id': _receipt,
              'revision': 1,
              'state': 'draft',
              'currency': 'EUR',
              'totals': {'net_minor': '200', 'tax_minor': '38', 'gross_minor': '238', 'currency': 'EUR'},
              'lines': <Object>[],
              'issue_receipt': 'supported',
              if (signed) 'tse': {'receipt_id': _receipt, 'tx_id': '00000000-0000-4000-8000-000000000501', 'action': 'sync'},
            };
      return http.Response(jsonEncode(body), signing ? status : 200, headers: {'content-type': 'application/json'}, request: r);
    }),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  var business = businesses.first;
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      tillPortFromApp,
      selectedWorkspaceClientProvider.overrideWithValue(client),
      currentWorkspaceProvider.overrideWith((ref) async => business()),
    ],
  );
  addTearDown(container.dispose);
  final shown = container.listen(currentWorkspaceProvider, (_, _) {});
  addTearDown(shown.close);
  if (read) await pumpEventQueue();
  final till = container.read(tillPortProvider);
  await till.draft(
    _ws,
    requestId: '00000000-0000-4000-8000-000000000901',
    lines: const [TillLine(itemId: '00000000-0000-4000-8000-000000000401', name: 'Brot', unit: 'piece', quantity: '1')],
  );
  if (businesses.length > 1) {
    business = businesses.last;
    container.invalidate(currentWorkspaceProvider);
    await pumpEventQueue();
  }
  await (till as TillSaleCancelPort).emptied(_ws, _receipt);
  // The calls go out in their order, on a thread of their own: once a later one is answered, those before it were asked.
  await client.functions.invoke('after-the-basket', body: const <String, Object?>{});
  return asked;
}

/// What the signing service is asked for the basket: [action].
Map<String, Object?> _told(String action) => {
  'workspace_id': _ws,
  'lifecycle': {'receipt_id': _receipt, 'action': action},
};

void main() {
  test('a basket emptied in France makes no call to the signing service', () async {
    expect(await _askedForEmptied([() => _business('FR')]), isEmpty);
  });

  test('a German basket with signing on is cancelled', () async {
    expect(await _askedForEmptied([() => _business('DE', signing: true)], signed: true), [_told('sync'), _told('emptied')]);
  });

  test('a German basket whose signing was switched off after its draft is cancelled', () async {
    expect(
      await _askedForEmptied([() => _business('DE', signing: true), () => _business('DE')], signed: true),
      [_told('sync'), _told('emptied')],
    );
  });

  test('a basket whose draft started a transaction is cancelled whatever the country says by now', () async {
    expect(
      await _askedForEmptied([() => _business('DE', signing: true), () => _business('FR')], signed: true),
      [_told('sync'), _told('emptied')],
    );
  });

  test('a German basket whose draft named no transaction is told as before', () async {
    expect(await _askedForEmptied([() => _business('DE')]), [_told('emptied')]);
  });

  test('a signing service that fails throws nothing at the till', () async {
    expect(await _askedForEmptied([() => _business('DE')], status: 503), [_told('emptied')]);
  });

  test('a business not read, not readable, or without a country is asked for', () async {
    final once = [_told('emptied')];
    expect(await _askedForEmptied([() => Completer<Workspace?>().future], read: false), once, reason: 'still being read');
    expect(await _askedForEmptied([() => throw StateError('offline')]), once, reason: 'could not be read');
    expect(await _askedForEmptied([() => null]), once, reason: 'no business answered');
    expect(await _askedForEmptied([() => _business('')]), once, reason: 'no country known');
    expect(await _askedForEmptied([() => _business('FR', id: 'another')]), once, reason: 'the country of another business');
  });
}
