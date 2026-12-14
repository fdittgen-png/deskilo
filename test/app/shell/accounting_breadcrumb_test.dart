// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4066 — the breadcrumb names each level once. "Accounting & VAT" is a daily
// page of Cash & accounting (#4836): the accounting page reads
// "Cash & accounting › Accounting & VAT", its exports page adds
// "Exports", never a name twice. A group that lists its entries directly and
// has an entry of its own name (Workspace setup in Spanish) is named once.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/app/shell/desk_breadcrumb.dart';
import 'package:deskilo/core/demo/data/device_prefs.dart';
import 'package:deskilo/core/locale/locale_controller.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo/l10n/app_localizations_es.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/demo_journeys.dart';
import '../../helpers/screens/desk_calendar.dart' show goTo;

List<String> _crumbs(WidgetTester tester) => [
  for (final c
      in tester.widget<DeskBreadcrumb>(find.byType(DeskBreadcrumb)).crumbs)
    c.label,
];

void main() {
  testWidgets('the exports page names Accounting & VAT once', (tester) async {
    await pumpDemo(tester, openHub: false, size: const Size(1440, 900));
    await goTo(tester, '/money/accounting/exports');
    const place = ['Cash & accounting', 'Accounting & VAT'];
    expect(_crumbs(tester), [...place, 'Exports']);
    await goTo(tester, '/money/accounting');
    expect(_crumbs(tester), place);
  });

  testWidgets('a group, its fold and an entry of another name keep all '
      'three', (tester) async {
    await pumpDemo(tester, openHub: false, size: const Size(1440, 900));
    await goTo(tester, '/vat');
    final en = AppLocalizationsEn();
    expect(_crumbs(tester).take(3), [
      'Cash & accounting',
      en.navLevelSetup,
      en.vatTitle,
    ]);
  });

  testWidgets('a group and its entry of the same name are named once', (
    tester,
  ) async {
    final es = AppLocalizationsEs();
    expect(es.uxNavWorkspace, es.configureWorkspaceTitle);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(),
          localeStoreProvider.overrideWithValue(
            InMemoryLocaleStore()..languageCode = 'es',
          ),
        ],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    ProviderScope.containerOf(
      tester.element(find.byType(DeskiloApp)),
    ).read(routerProvider).go('/setup');
    await tester.pumpAndSettle();
    final crumbs = _crumbs(tester);
    expect(crumbs.first, es.uxNavWorkspace);
    expect(crumbs.where((c) => c == es.uxNavWorkspace), hasLength(1));
    ProviderScope.containerOf(
      tester.element(find.byType(DeskiloApp)),
    ).read(routerProvider).go('/availability');
    await tester.pumpAndSettle();
    expect(_crumbs(tester).take(2), [es.uxNavWorkspace, es.availabilityTitle]);
  });
}
