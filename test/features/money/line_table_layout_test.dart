// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the lines of a quote stand on the page: rows of a table while there is room for them, cards on a phone. Positions
// are measured, no picture is compared.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_editor_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

/// Line [i] of the quote, wanted by [day] when it has a day of its own.
StandaloneLine _line(int i, {DateTime? day}) => StandaloneLine(
  description: 'Consulting $i',
  quantity: '2',
  unitCode: 'day',
  unitLabel: 'day',
  unitPrice: '450.00',
  lineNo: '${i}0',
).withRequestedOn(day);

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The part [part] of line [i].
Finder _at(int i, String part) => find.byKey(ValueKey('standalone-line-$i-$part'));

/// Opens a quote of four lines on a page of [size], read in [locale] at the text [scale]; the first line is wanted by
/// a day of its own when it is [dated].
Future<void> _open(WidgetTester tester, Size size, {String locale = 'en', double scale = 1, bool dated = false}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  var now = DateTime(2026, 11, 21);
  final quotes = FakeCustomerQuoteRepository(clock: () => now);
  final customers = FakeBillingCustomerRepository();
  await pumpApp(
    tester,
    null,
    locale: Locale(locale),
    router: GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const CustomerQuoteEditorScreen(quoteId: 'quote-1')),
      ],
    ),
    overrides: [
      ...standardTestOverrides(),
      customerQuoteRepositoryProvider.overrideWithValue(quotes),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      billingCustomersReadableProvider.overrideWithValue(true),
      myPermissionsProvider.overrideWithValue(const {
        WorkspacePermission.issueInvoices,
        WorkspacePermission.viewFinances,
      }),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  now = container.read(clockProvider).now();
  customers.seed(
    workspaceId,
    const BillingParty(
      subjectId: 'c-1',
      revision: 1,
      capacity: 'business',
      draft: BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas', countryCode: 'FR'),
    ),
  );
  await quotes.saveDraft(
    workspaceId,
    input: QuoteDraftInput(
      subjectId: 'c-1',
      issuedOn: DateTime(now.year, now.month, now.day),
      validUntil: DateTime(now.year, now.month, now.day + 30),
      lines: [for (var i = 1; i <= 4; i++) _line(i, day: dated && i == 1 ? DateTime(now.year, now.month, now.day + 9) : null)],
    ),
  );
  container
    ..invalidate(billingCustomersProvider(workspaceId))
    ..invalidate(customerQuoteProvider((workspaceId: workspaceId, quoteId: 'quote-1')));
  await _settle(tester);
}

/// Whether the fields of line [i] stand side by side, in the order a person reads them.
void _expectRow(WidgetTester tester, int i) {
  final parts = [for (final part in const ['description', 'quantity', 'unit', 'price']) tester.getRect(_at(i, part))];
  for (final (before, after) in [for (var p = 1; p < parts.length; p++) (parts[p - 1], parts[p])]) {
    expect(after.left, greaterThanOrEqualTo(before.right), reason: 'the fields of line $i do not cover each other');
    expect(after.center.dy, closeTo(before.center.dy, 1), reason: 'the fields of line $i stand on one line');
  }
}

void main() {
  // words are measured in the app's font: every letter of the test font is a square
  setUpAll(loadRealFonts);

  testWidgets('a quote of four lines shows them all, and the way to add one, without scrolling at 1440 x 900', (tester) async {
    await _open(tester, const Size(1440, 900));
    // the actions of the page stand at its foot, over whatever is below them
    final foot = tester.getRect(find.byKey(const ValueKey('quote-save-draft'))).top;
    for (var i = 0; i < 4; i++) {
      _expectRow(tester, i);
      expect(tester.getRect(find.byKey(ValueKey('standalone-line-$i'))).bottom, lessThanOrEqualTo(foot));
      expect(tester.widget<Text>(_at(i, 'total')).data, contains('900.00'));
    }
    expect(tester.getRect(find.byKey(const ValueKey('quote-add-line'))).bottom, lessThanOrEqualTo(foot));
    expect(find.byKey(const ValueKey('quote-lines-head')), findsOneWidget, reason: 'the headings stand once');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the room of a tablet has rows, and each field still says its name to a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester, const Size(768, 1024));
    _expectRow(tester, 0);
    expect(find.descendant(of: _at(0, 'price'), matching: find.text('Unit price')), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Unit price')), findsNWidgets(4));
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('a phone has a card for each line: the number in its head, quantity and unit side by side, the total last', (tester) async {
    await _open(tester, const Size(390, 844));
    expect(find.byKey(const ValueKey('quote-lines-head')), findsNothing);
    final description = tester.getRect(_at(0, 'description'));
    final quantity = tester.getRect(_at(0, 'quantity'));
    final unit = tester.getRect(_at(0, 'unit'));
    expect(tester.getRect(find.byKey(const ValueKey('quote-line-0-no'))).bottom, lessThanOrEqualTo(description.top));
    expect(quantity.top, greaterThanOrEqualTo(description.bottom));
    expect(unit.left, greaterThanOrEqualTo(quantity.right));
    expect(unit.center.dy, closeTo(quantity.center.dy, 1));
    expect(tester.getRect(_at(0, 'total')).top, greaterThanOrEqualTo(tester.getRect(_at(0, 'price')).bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the day a line is wanted by is a column only while the lines have days of their own', (tester) async {
    await _open(tester, const Size(1440, 900));
    final day = find.byKey(const ValueKey('quote-line-0-wanted-by-field'));
    expect(day, findsNothing);
    await tester.tap(_at(0, 'more'));
    await _settle(tester);
    expect(tester.getRect(day).top, greaterThan(tester.getRect(_at(0, 'price')).bottom));
    expect(find.byKey(const ValueKey('quote-line-1-wanted-by-field')), findsNothing);
  });

  testWidgets('lines with days of their own show them without being opened', (tester) async {
    await _open(tester, const Size(1440, 900), dated: true);
    for (var i = 0; i < 4; i++) {
      expect(find.byKey(ValueKey('quote-line-$i-wanted-by-field')), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  for (final width in const [390.0, 768.0]) {
    testWidgets('German at twice the size of text keeps every line inside a page of $width px', (tester) async {
      await _open(tester, Size(width, 900), locale: 'de', scale: 2, dated: true);
      for (var i = 0; i < 4; i++) {
        await tester.ensureVisible(_at(i, 'more'));
        await tester.tap(_at(i, 'more'));
        await _settle(tester);
        final line = tester.getRect(find.byKey(ValueKey('standalone-line-$i')));
        expect(line.left, greaterThanOrEqualTo(0));
        expect(line.right, lessThanOrEqualTo(width));
      }
      expect(tester.takeException(), isNull);
    });
  }
}
