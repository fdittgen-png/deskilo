// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Tab goes through the legal identity of a business and through the form of a customer from the first field to the last
// and leaves none out, in a wide window with fields side by side and on a phone with one column.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:deskilo/features/money/application/billing_customer_commands.dart';
import 'package:deskilo/features/money/domain/sales_policy.dart';
import 'package:deskilo/features/money/presentation/widgets/billing_customer_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/mock_providers.dart';
import '../helpers/pump_app.dart';

/// Presses Tab until every text field on the page was reached, and expects them in the order they stand in.
Future<void> _expectWalk(WidgetTester tester) async {
  final fields = find.byType(AppTextField, skipOffstage: false).evaluate().toList();
  expect(fields, hasLength(greaterThan(4)));
  final walked = <Element>[];
  for (var press = 0; press < 120 && walked.length < fields.length; press++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    FocusManager.instance.primaryFocus?.context?.visitAncestorElements((at) {
      if (at.widget is! AppTextField) return true;
      if (!walked.contains(at)) walked.add(at);
      return false;
    });
  }
  String name(Element at) => (at.widget as AppTextField).label;
  expect(walked.map(name).toList(), fields.map(name).toList());
}

void main() {
  for (final size in const [Size(1440, 900), Size(390, 844)]) {
    testWidgets('the legal identity at ${size.width}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(overrides: standardTestOverrides(), child: const DeskiloApp()));
      await tester.pumpAndSettle();
      unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/legal-identity'));
      await tester.pumpAndSettle();
      await _expectWalk(tester);
    });

    testWidgets('the form of a customer at ${size.width}', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              child: const Text('open'),
              onPressed: () => unawaited(
                showBillingCustomerSheet(
                  context,
                  commands: BillingCustomerCommands(FakeBillingCustomerRepository()),
                  business: (id: 'ws', country: 'FR', byCode: null),
                  may: (
                    change: true,
                    capacity: true,
                    vatLookup: true,
                    paymentMethod: true,
                    policies: {SalesPolicy.partialDelivery, SalesPolicy.deliveryCharges},
                    groups: (groups: const [], failure: null),
                  ),
                ),
              ),
            ),
          ),
        ),
        size: size,
        overrides: standardTestOverrides(),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await _expectWalk(tester);
    });
  }
}
