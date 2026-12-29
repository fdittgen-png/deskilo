// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The tax reference is longer than one server answer: over a server that cuts
// at 1,000 rows without saying so, the whole of it is read, and a French
// business is told its tax falls due on receipts.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/demo/data/stores.dart' show InMemoryCacheStore;
import 'package:deskilo/core/instance/data/installation_tax_reference.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/content_range.dart';

/// The server's own cap: never more rows in one answer.
const _serverCap = 1000;

/// The seeded rows in the server's order, filled up where they are fewer than
/// one answer and a half.
List<Map<String, Object?>> _serverRows() {
  final json = jsonDecode(File('assets/instance/tax_reference.json').readAsStringSync());
  final rows = [
    for (final row in (json is List ? json : (json as Map)['rows'] as List)) {...(row as Map).cast<String, Object?>()},
  ];
  while (rows.length < _serverCap * 3 ~/ 2) {
    rows.add({...rows.firstWhere((r) => r['domain'] == 'subdivision'), 'key': 'ZZ-${rows.length}'});
  }
  String order(Map<String, Object?> r) => '${r['domain']}|${r['country']}|${r['key']}|${r['valid_from']}';
  return rows..sort((a, b) => order(a).compareTo(order(b)));
}

SupabaseClient _server(List<Map<String, Object?>> rows, List<Uri> asked) => SupabaseClient(
  'http://localhost',
  'anon',
  httpClient: MockClient((request) async {
    asked.add(request.url);
    final offset = int.parse(request.url.queryParameters['offset'] ?? '0');
    final limit = int.parse(request.url.queryParameters['limit'] ?? '$_serverCap');
    final page = rows.skip(offset).take(limit < _serverCap ? limit : _serverCap).toList();
    return http.Response(
      jsonEncode(page),
      200,
      headers: {
        'content-type': 'application/json; charset=utf-8',
        ...contentRange(page.length, offset: offset, total: rows.length),
      },
      request: request,
    );
  }),
  authOptions: const AuthClientOptions(autoRefreshToken: false),
);

/// A source of the rows a test names.
class _Rows implements TaxReferenceSource {
  _Rows(this.rows);
  final List<TaxReferenceRow> rows;
  @override
  Future<TaxReferenceSet> load({TaxDomain? domain, String? country}) async => TaxReferenceSet(rows);
}

void main() {
  test('more rows than a server that cuts at 1,000 gives at once: all are read, and France is due on receipts', () async {
    final asked = <Uri>[];
    final rows = _serverRows();
    final set = await readInstallationTaxReference(_server(rows, asked), InMemoryCacheStore());
    expect(set.rows, hasLength(rows.length));
    expect(asked, hasLength(2), reason: 'two pages, and nothing after the last row');
    expect(taxPointBasisOf(InvoiceLegal.fromJson(const {}), 'FR', reference: set).onReceipts, isTrue);
    expect(set.rows.where((r) => r.domain.wire == 'vat_id_pattern'), isNotEmpty);
  });

  test("an answer without a country's tax point is completed from the bundled copy, its own rows kept", () async {
    final all = TaxReferenceSet.parse(_serverRows());
    final cut = [for (final r in all.rows) if (r.domain != TaxDomain.taxPoint) r];
    final set = await TaxPointCompletedSource(_Rows(cut), () async => all).load();
    expect(taxPointBasisOf(InvoiceLegal.fromJson(const {}), 'FR', reference: set).onReceipts, isTrue);
    expect(set.rows, hasLength(all.rows.length));
    final whole = await TaxPointCompletedSource(_Rows(all.rows), () async => all).load();
    expect(whole.rows, hasLength(all.rows.length), reason: 'nothing is added to a whole answer');
    expect((await TaxPointCompletedSource(_Rows(const []), () async => all).load()).isEmpty, isTrue);
  });
}
