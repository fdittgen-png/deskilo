// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the cursor stands when a new quotation or a new order opens through the app's own route: in no field, so the
// form is read from its top.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_editor_screen.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

void main() {
  for (final (name, route, page) in [
    ('quotation', Routes.moneyQuoteNew, CustomerQuoteEditorScreen),
    ('order', Routes.moneyOrderNew, CustomerOrderEditorScreen),
  ]) {
    for (final size in const [Size(390, 844), Size(1440, 900)]) {
      testWidgets('a new $name at ${size.width.toInt()} opens with the cursor in no field', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ...standardTestOverrides(
                workspace: FakeWorkspaceRepository.withWorkspace(
                  featureFlags: {for (final f in WorkspaceFeature.values) f.dbKey: true},
                ),
              ),
              customerQuoteRepositoryProvider.overrideWithValue(FakeCustomerQuoteRepository(clock: DateTime.now)),
              customerOrderRepositoryProvider.overrideWithValue(FakeCustomerOrderRepository(clock: DateTime.now)),
            ],
            child: const DeskiloApp(),
          ),
        );
        await tester.pumpAndSettle();
        unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(route));
        await tester.pumpAndSettle();
        expect(find.byType(page), findsOneWidget);
        final focused = tester.widgetList<EditableText>(find.byType(EditableText)).where((f) => f.focusNode.hasFocus);
        expect(focused, isEmpty);
      });
    }
  }
}
