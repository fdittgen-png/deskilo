// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Names in Me that led a person to expect something else: the place that opens first is no favourite, the calendar a class
// is saved to is the device's, the page for a new conversation is called as the button that opens it, the switch of the
// new Me names the destinations as the dock does, and "Nobody" sees my contact details, except whoever a business of
// mine lets keep its members.
import 'package:deskilo/core/ui/me_kit/me_page.dart';
import 'package:deskilo/features/directory/presentation/account_messenger_screen.dart';
import 'package:deskilo/features/me/domain/visibility.dart';
import 'package:deskilo/features/me/presentation/known_businesses_list.dart';
import 'package:deskilo/features/me/presentation/me_shell.dart' show MeTab;
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/which_me.dart';
import 'me_app.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

final _contacts = VisibilityField.contactChannels.wire;

FakeMeRepository _me() => FakeMeRepository(
  accounts: {
    'user-1': FakeAccount(name: 'Ana Weber', email: 'ana@example.com', spaces: {'ws-1'}),
  },
  spaceLabels: {'ws-1': 'Atelier'},
);

Future<void> _choose(WidgetTester tester, VisibilityAudience audience) async {
  final pill = _key('me-audience-$_contacts-${audience.name}');
  await tester.ensureVisible(pill);
  await tester.pumpAndSettle();
  await tester.tap(pill);
  await tester.pumpAndSettle();
  // a wider choice is asked about first
  final wider = _key('visibility-widen-confirm');
  if (wider.evaluate().isEmpty) return;
  await tester.tap(wider);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the place that opens first has the sign of a start page, and says so', (tester) async {
    final router = await pumpMeApp(tester, workspace: twoSpaces(), extraOverrides: [newMe()]);
    await goTo(tester, router, '/me/spaces/manage');
    final button = _key('profile-default-ws-2');
    IconData? sign() => tester.widget<Icon>(find.descendant(of: button, matching: find.byType(Icon))).icon;
    expect(tester.widget<IconButton>(button).tooltip, 'Open first');
    expect(sign(), Icons.home_outlined);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(button).tooltip, 'Opens first');
    expect(sign(), Icons.home_rounded);
  });

  testWidgets('the page for a new conversation is called so wherever it was opened from', (tester) async {
    await pumpApp(tester, const AccountMessengerScreen(), overrides: standardTestOverrides());
    await tester.pumpAndSettle();
    expect(tester.widget<MePage>(find.byType(MePage)).title, 'New conversation');
  });

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('Nobody sees my contact details: who still does is said, with the way to the list, at '
        '${size.width.toInt()}', (tester) async {
      final router = await pumpMeApp(tester, workspace: twoSpaces(), me: _me(), size: size, extraOverrides: [newMe()]);
      await goTo(tester, router, '/me/account');
      await _choose(tester, VisibilityAudience.nobody);
      expect(
        find.text('Administrators of your businesses still see what your membership needs.'),
        findsOneWidget,
      );
      expect(find.byType(KnownBusinessesList).hitTestable(), findsNothing);
      await tester.tap(_key('visibility-contact-known'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(KnownBusinessesList), matching: find.text('Businesses that know me')).hitTestable(),
        findsOneWidget,
      );
      // for any other answer the choice says it all
      await _choose(tester, VisibilityAudience.mySpaces);
      expect(_key('visibility-contact-known'), findsNothing);
    });
  }

  test('the calendar a class is saved to is the one of the device, in every language', () async {
    const device = {'en': "Add to this device's calendar", 'de': 'Gerät', 'fr': 'appareil', 'es': 'dispositivo', 'it': 'dispositivo'};
    for (final MapEntry(key: language, value: word) in device.entries) {
      final l10n = await AppLocalizations.delegate.load(Locale(language));
      expect(l10n.classAddToCalendar, contains(word), reason: language);
    }
  });

  test('the switch of the new Me names its destinations as they are, in every language', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      for (final tab in MeTab.navigation) {
        expect(l10n.featurePersonalShellDesc, contains(tab.compactLabel(l10n)), reason: '$locale');
      }
    }
  });
}
