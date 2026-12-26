// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A price of 0 is said in words on a till key and in the services a business publishes; an amount is written as before, and
// a service that comes with a fee is not free.
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:deskilo/features/directory/presentation/public_service_line.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/presentation/till_keys.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// What the page of a business says of a service at [cents] with [fees].
String _public(int cents, {int? fees}) {
  final service = PublicService(name: 'Tour', priceMinor: cents, currency: 'EUR', taxTreatment: PublicTaxTreatment.included, feesMinor: fees);
  return publicServiceTerms(_en, service, publicServicePrice(_en, service, (c) => 'EUR $c'));
}

void main() {
  test('a published service says that it is free of charge, without a word on the tax; a fee is not free', () {
    expect(_public(0), _en.itemPriceFree);
    expect(_public(1500), startsWith('EUR 1500 · '));
    expect(_public(0, fees: 500), startsWith('EUR 0 · '));
  });

  testWidgets('a till key says what is free, and the amount of what is not', (tester) async {
    await pumpApp(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => Column(
            children: [
              for (final (id, cents, weighed) in [('flyer', 0, false), ('bread', 250, false), ('peel', 0, true)])
                SizedBox(
                  width: 120,
                  height: 90,
                  child: tillKeyLabel(context, TillKey(id: id, name: id, unit: 'piece', grossMinor: cents, currency: 'EUR', weighed: weighed)),
                ),
            ],
          ),
        ),
      ),
    );
    String said(String id) => tester.widget<Text>(find.byKey(ValueKey('till-key-price-$id'))).data!;
    expect((said('flyer'), said('peel')), (_en.itemPriceFree, _en.itemPriceFree));
    expect(said('bread'), contains('2.50'));
    expect(tester.takeException(), isNull);
  });
}
