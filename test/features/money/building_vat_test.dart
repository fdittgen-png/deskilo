// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The VAT of work on a building abroad is one rule in two languages: buildingVat here and public.building_vat_category on the server.
// Every building_vat_category(...) case the pgTAP file 1446 runs against the database is run through the Dart twin.
import 'dart:io';

import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

final _case = RegExp(
  r"^select is\(public\.building_vat_category\('([a-z_]*)','([a-z_]*)','([A-Za-z]*)','([A-Za-z]*)',(true|false),(true|false),'([a-z]*)'\), '([A-Za-z_]*)'",
  multiLine: true,
);

void main() {
  test('every SQL case of the rule gives the same answer in Dart', () {
    final sql = File('supabase/tests/database/1446_building_abroad.sql').readAsStringSync();
    final cases = _case.allMatches(sql).toList();
    expect(cases, hasLength('select is(public.building_vat_category('.allMatches(sql).length), reason: 'every case is read');
    expect(cases.length, greaterThanOrEqualTo(18));
    for (final m in cases) {
      final got = buildingVat(
        treatment: VatTreatment.fromWire(m.group(1)),
        sellerVatRegistered: m.group(2) == 'vat_registered',
        sellerCountry: m.group(3)!,
        place: (country: m.group(4)!, known: m.group(5) == 'true', reviewed: m.group(6) == 'true'),
        buyerCapacity: m.group(7)!,
        reference: ActiveTaxReference.current,
      );
      expect(got.ask?.wire ?? got.category, m.group(8), reason: m.group(0));
    }
  });
}
