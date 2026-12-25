// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Choosing a language in Settings switches the app immediately and
// persists; System default clears it.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/locale/locale_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/open_my_account.dart';
import '../../helpers/which_me.dart';

/// In-memory [LocaleStore] so widget tests never touch SharedPreferences.
class InMemoryLocaleStore implements LocaleStore {
  InMemoryLocaleStore({this.code});

  String? code;

  @override
  Future<String?> read() async => code;

  @override
  Future<void> write(String? languageCode) async => code = languageCode;
}

Future<void> pumpSettings(
  WidgetTester tester, {
  required InMemoryLocaleStore store,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(), newMe(),
        localeStoreProvider.overrideWithValue(store),
        
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await openMyAccount(tester); // #1823: My account is in Me
  await tester.pumpAndSettle();
}

/// The settings list outgrew the 800×600 test viewport; the Language tile
/// can sit below the fold (lazy list) or be only partially on-screen.
Future<void> revealTile(WidgetTester tester, String title) async {
  await tester.scrollUntilVisible(
    find.text(title),
    80,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(find.text(title));
  await tester.pumpAndSettle();
}

Finder languageTile(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(ListTile));

void main() {
  testWidgets(
      'settings shows the Language tile with the current selection — '
      'system default when no override is stored', (tester) async {
    await pumpSettings(tester, store: InMemoryLocaleStore());
    await revealTile(tester, 'Language');

    expect(find.byIcon(Icons.language), findsOneWidget);
    // Scoped: the Theme tile's subtitle also reads "System default".
    expect(
      find.descendant(
        of: languageTile('Language'),
        matching: find.text('System default'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a stored override is shown as its endonym', (tester) async {
    await pumpSettings(tester, store: InMemoryLocaleStore(code: 'fr'));
    await revealTile(tester, 'Langue');

    // The whole app already runs in French, tile included.
    expect(find.text('Langue'), findsOneWidget);
    expect(find.text('Français'), findsOneWidget);
  });

  testWidgets(
      'picking Deutsch flips the MaterialApp locale immediately and '
      'persists to the store', (tester) async {
    final store = InMemoryLocaleStore();
    await pumpSettings(tester, store: store);
    expect(find.text('Privacy and account'), findsWidgets); // #1823: in Me

    await revealTile(tester, 'Language');
    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();

    // The dialog offers system default plus all five endonyms (scoped to
    // the radio — tile subtitles behind the dialog also carry the text).
    expect(
      find.widgetWithText(RadioListTile<String>, 'System default'),
      findsOneWidget,
    );
    for (final endonym in [
      'Deutsch',
      'English',
      'Français',
      'Español',
      'Italiano',
    ]) {
      expect(find.text(endonym), findsOneWidget);
    }

    await tester.tap(find.text('Deutsch'));
    await tester.pumpAndSettle();

    // No restart: My account (in Me) now renders in German.
    expect(find.text('Privatsphäre und Konto'), findsWidgets);
    expect(find.text('Sprache'), findsOneWidget);
    expect(find.text('Deutsch'), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Profile & account'), findsNothing);
    expect(store.code, 'de');
  });

  testWidgets(
      'System default returns to the platform locale and clears the store',
      (tester) async {
    final store = InMemoryLocaleStore(code: 'de');
    await pumpSettings(tester, store: store);
    expect(find.widgetWithText(AppBar, 'Profil und Konto'), findsOneWidget);

    await revealTile(tester, 'Sprache');
    await tester.tap(find.text('Sprache'));
    await tester.pumpAndSettle();
    // Scoped: the Theme tile's subtitle also reads "Systemstandard".
    await tester.tap(
      find.widgetWithText(RadioListTile<String>, 'Systemstandard'),
    );
    await tester.pumpAndSettle();

    // The test platform locale is en_US, so English is back.
    expect(find.widgetWithText(AppBar, 'Profile & account'), findsOneWidget); // #1823: in Me
    expect(find.widgetWithText(AppBar, 'Profil und Konto'), findsNothing);
    expect(store.code, isNull);
  });

  testWidgets('#3647 — the picker says which languages exist and what a '
      'device in another language shows', (tester) async {
    await pumpSettings(tester, store: InMemoryLocaleStore());
    await revealTile(tester, 'Language');
    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();
    expect(
      find.text('DesKilo is available in the languages below. A device set '
          'to any other language shows it in English.'),
      findsOneWidget,
    );
  });
}
