// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The editor of a quote, an order or an invoice on a page of its own, for the tests that measure where its parts stand:
// alone in the window, or in the app's own shell with the menu of the business open beside it.
import 'package:deskilo/app/shell/desk_frame.dart';
import 'package:deskilo/app/theme.dart';
import 'package:deskilo/core/ui/kit/page_title.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show vatRatesProvider;
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../helpers/pump_app.dart';

/// The rates of a business that charges VAT: the usual one, a reduced one and one whose name says why nothing is due.
const documentRates = [
  VatRate(id: 'r-20', label: 'Standard', percent: 20, isDefault: true),
  VatRate(id: 'r-55', label: 'Reduced', percent: 5.5, groupKey: 'reduced'),
  VatRate(id: 'r-0', label: 'Exempt', percent: 0, category: 'E', exemptionReason: 'Article 261 of the tax code'),
];

/// Shows [screen] on a page of [size], read in [locale] at the text [scale]. With [shell] it is the page at [path] in the
/// app's theme, under the top bar and beside the menu, for a business that charges the [documentRates], or no VAT when it
/// is [untaxed].
Future<void> pumpDocumentPage(
  WidgetTester tester, {
  required String path,
  required Widget screen,
  required Size size,
  required List<Override> overrides,
  String locale = 'en',
  double scale = 1,
  bool shell = false,
  bool untaxed = false,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final at = shell ? path : '/';
  final router = GoRouter(
    initialLocation: at,
    routes: [GoRoute(path: at, builder: (_, _) => screen)],
  );
  await pumpApp(
    tester,
    null,
    locale: Locale(locale),
    router: router,
    theme: shell ? DeskiloTheme.light() : null,
    frame: shell && size.width >= 840
        ? (page) => PageNameScope(path: path, child: DeskFrame(router: router, path: path, child: page))
        : null,
    overrides: [
      ...overrides,
      if (shell) ...[
        vatRatesProvider.overrideWith((ref) async => documentRates),
        businessNoVatProvider.overrideWithValue(untaxed ? (exempt: true, wording: '') : null),
      ],
    ],
  );
}
