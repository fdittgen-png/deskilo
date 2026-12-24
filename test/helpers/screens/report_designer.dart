// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Shared pump/fixtures that used to live in report_designer_test.dart and were borrowed by
// importing that test file (#2601). Moved verbatim.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../navigation.dart';

/// Replaces the bands of the open document by the ready-made report [preset], which makes them its own.
Future<void> pickPreset(WidgetTester tester, String preset) async {
  for (final key in ['invoice-template-presets', 'invoice-template-preset-$preset']) {
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }
}

/// Opens the editor page from the Invoices header.
Future<void> openEditor(WidgetTester tester) async {
  await tapInvoicingTool(tester, 'invoice-template-button');
  expect(find.byKey(const ValueKey('report-editor-page')), findsOneWidget);
}
