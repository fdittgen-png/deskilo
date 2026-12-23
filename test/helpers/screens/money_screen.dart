// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Shared pump/fixtures that used to live in money_screen_test.dart and were borrowed by
// importing that test file (#2601). Moved verbatim.

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/money/domain/expense_category.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../demo_money.dart';
import '../fake_event_repository.dart';
import '../mock_providers.dart';

Future<DemoMoney> pumpMoney(
  WidgetTester tester, {
  DemoMoney? money,
  FakeEventRepository? events,
  FakeWorkspaceRepository? workspace,
  List<Override> extraOverrides = const [],

  /// #4512 -- the business's expense categories; the five it starts with when null.
  ExpenseCategoryRepository? expenseCategories,

  /// The scope's retry policy for a failed read; null keeps Riverpod's own.
  Duration? Function(int retryCount, Object error)? retry,
}) async {
  // Portrait viewport (#284 idiom): the 800×600 default is LANDSCAPE and
  // would engage the money split; feature tests exercise the column.
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  money ??= DemoMoney();
  // #720 — these tests exercise the CLASSIC column (every card and
  // button on one page); the faces have their own file.
  workspace ??= FakeWorkspaceRepository.withWorkspace();
  final ws = workspace.workspaces.first;
  workspace.workspaces[0] = ws.copyWith(
    featureFlags: {...ws.featureFlags, 'financeFaces': false},
  );
  await tester.pumpWidget(
    ProviderScope(
      retry: retry,
      overrides: standardTestOverrides(
        money: money,
        events: events,
        workspace: workspace,
        expenseCategories: expenseCategories,
      ).followedBy(extraOverrides).toList(),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('My finances'));
  await tester.pumpAndSettle();
  return money;
}

/// A workspace whose owner configured how-to-pay details (#155, #192).
FakeWorkspaceRepository workspaceWithInstructions() {
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.workspaces[0] = workspace.workspaces[0].copyWith(
    paymentInstructions: const {
      'iban': 'DE89 3704 0044 0532 0130 00',
      'paypal_me': 'deskilo',
      'reference': 'DesKilo member period',
      'wero': '+49 170 0000000',
      'lydia': '+33 6 00 00 00 00',
      'wise': '@deskilo',
    },
  );
  return workspace;
}

/// Opens the list of services in the sheet that adds one to the month, and chooses the one that reads [label].
Future<void> chooseService(WidgetTester tester, String label) async {
  await tester.tap(find.byType(AppDropdownField<ServiceItem>));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}
