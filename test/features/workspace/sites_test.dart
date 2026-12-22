// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #945 — sites: the model and the screen.

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/features/workspace/domain/site.dart';
import 'package:deskilo/features/workspace/presentation/screens/sites_screen.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/settings_sections.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

/// Opens the form of a new site from the Sites page, in a window [size] large. The business is at Via Brera 7, Milano.
Future<FakeWorkspaceRepository> _newSite(WidgetTester tester, Size size) async {
  final repo = FakeWorkspaceRepository.withWorkspace(featureFlags: {'multiSite': true});
  repo.workspaces[0] = repo.workspaces[0].copyWith(
    street: 'Via Brera 7',
    postalCode: '20121',
    city: 'Milano',
    countryCode: 'IT',
    vatId: 'IT01234567890',
    legalId: 'MI-1234567',
    invoiceLegal: {'subdivision': 'MI'},
  );
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: standardTestOverrides(workspace: repo),
    child: const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SitesScreen(),
    ),
  ));
  await tester.pumpAndSettle();
  await _tap(tester, 'sites-add');
  return repo;
}

/// Taps the control keyed [key] and waits until the screen rests.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

/// What the field keyed [key] holds.
String _text(WidgetTester tester, String key) => tester
    .widget<EditableText>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText)))
    .controller
    .text;

void main() {
  for (final (size, frame, beside) in const [
    (Size(390, 844), 'task-sheet', false),
    (Size(768, 1024), 'task-dialog', true),
    (Size(1440, 900), 'task-side-panel', true),
  ]) {
    testWidgets('the form of a site at ${size.width.toInt()} px: $frame, the post code ${beside ? 'beside' : 'above'} the city',
        (tester) async {
      await loadRealFonts();
      await _newSite(tester, size);
      expect(find.byKey(ValueKey(frame)), findsOneWidget);
      expect(find.byKey(const ValueKey('site-save')).hitTestable(), findsOneWidget);
      final postal = tester.getRect(find.byKey(const ValueKey('site-postal')));
      final city = tester.getRect(find.byKey(const ValueKey('site-city')));
      expect(postal.top == city.top, beside);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a new site is filled with the business\'s address, not with its numbers, and is saved as it stands', (
    tester,
  ) async {
    final repo = await _newSite(tester, const Size(900, 1600));
    final l10n = tester.element(find.byKey(const ValueKey('site-name'))).l10n;
    expect(
      [for (final key in ['site-street', 'site-postal', 'site-city', 'site-country']) _text(tester, key)],
      ['Via Brera 7', '20121', 'Milano', '${l10n.countryNameIT} · IT'],
    );
    expect(find.text('Milano'), findsNWidgets(2), reason: 'the city, and the province of the business');
    expect([for (final key in ['site-vat', 'site-legal', 'site-name']) _text(tester, key)], ['', '', '']);
    await tester.enterText(find.byKey(const ValueKey('site-name')), 'Annexe');
    await _tap(tester, 'site-save');
    expect(repo.siteWrites, ['new:Annexe']);
    final site = repo.sites.last;
    expect((site.street, site.postalCode, site.city, site.countryCode), ('Via Brera 7', '20121', 'Milano', 'IT'));
    expect((site.vatId, site.legalId), ('', ''));
  });

  test('a site reads its row and prints its postal block', () {
    final s = Site.fromRow({
      'id': 's1', 'workspace_id': 'ws-1', 'name': 'Annexe Agde',
      'street': '12 quai du Port', 'postal_code': '34300', 'city': 'Agde',
      'country_code': 'FR', 'legal_id': '10825191900024', 'is_default': false, 'sort_order': 1,
    });
    expect(s.postalBlock, '12 quai du Port\n34300 AGDE');
    expect(s.hasAddress, isTrue);
    expect(Site.fromRow(const {'id': 'x'}).hasAddress, isFalse);
    // #948 — a distinct legal entity's own numbers ride on the site.
    final entity = Site.fromRow({'id': 'e', 'vat_id': 'FR12901234567', 'tax_exemption_reason': 'art. 293 B'});
    expect((entity.vatId, entity.taxExemptionReason), ('FR12901234567', 'art. 293 B'));
    expect(entity.copyWith(vatId: '').vatId, '');
  });

  testWidgets('the Sites screen lists the default site, adds one through '
      'the sheet, and assigns a level to it', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace(
      featureFlags: {'multiSite': true},
    )..sites.add(const Site(id: 'default', workspaceId: 'ws-1', name: 'Test Space', street: '1 rue du Test', city: 'Pézenas', isDefault: true));
    await tester.pumpWidget(ProviderScope(
      overrides: standardTestOverrides(workspace: workspace),
      child: const DeskiloApp(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await showWorkspaceSettings(tester);
    final tile = find.byKey(const ValueKey('settings-sites'));
    await tester.scrollUntilVisible(tile, 300, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('site-default')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('sites-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('site-name')), 'Annexe Agde');
    await tester.enterText(find.byKey(const ValueKey('site-street')), '12 quai du Port');
    await tester.enterText(find.byKey(const ValueKey('site-city')), 'Agde');
    await tester.tap(find.byKey(const ValueKey('site-save')));
    await tester.pumpAndSettle();
    expect(workspace.siteWrites, ['new:Annexe Agde']);
    expect(find.text('Annexe Agde'), findsOneWidget);
  });
}
