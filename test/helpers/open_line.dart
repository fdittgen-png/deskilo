// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The editor of a quote, an order or an invoice keeps what a line has beyond its row (the item or service, the variant,
// the pieces, the address, where the price comes from) in a part that opens under it. A test that reads or taps one of
// those opens the line first.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens the part under line [index], counted from 0; does nothing when it is open.
Future<void> openLine(WidgetTester tester, int index) async {
  final button = find.byKey(ValueKey('standalone-line-$index-more'));
  if (find.descendant(of: button, matching: find.byIcon(Icons.expand_less)).evaluate().isNotEmpty) return;
  await tester.ensureVisible(button);
  await tester.pump();
  await tester.tap(button);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}
