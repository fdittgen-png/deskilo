// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The longer words of Me, in German and in letters larger by a third, on a phone, a tablet and at the desk: a search
// that finds nothing with its two buttons, what is late in two currencies, and the note under "Nobody". A line that does
// not fit throws, and fails the test.
import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/core/demo/data/device_prefs.dart';
import 'package:deskilo/core/locale/locale_controller.dart';
import 'package:deskilo/features/me/domain/personal_workspace_refs.dart';
import 'package:deskilo/features/me/domain/visibility.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/my_finances_screen.dart' show invoice;
import '../../helpers/which_me.dart';
import 'me_app.dart';

const _home = '0ea54888-a3d7-441f-a025-ee4576cf2fa9';
const _one = '00000000-0000-4000-8000-00005631f001';

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// Whether [key] stands whole between the edges of the window.
void _fits(WidgetTester tester, String key) {
  final at = tester.getRect(_key(key)), width = tester.view.physicalSize.width;
  expect(at.left >= 0 && at.right <= width, isTrue, reason: '$key at $at on $width');
}

void main() {
  for (final size in const [Size(390, 2400), Size(768, 1024), Size(1440, 900)]) {
    testWidgets('German at 1.3 on ${size.width.toInt()}', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final me =
          FakeMeRepository(
              accounts: {
                'user-1': FakeAccount(name: 'Ana Weber', email: 'ana@example.com', spaces: {'ws-1'}),
              },
              spaceLabels: {'ws-1': 'Atelier'},
            )
            ..workspaceRefs = PersonalWorkspaceRefs.fromJson({
              'home': {'installation_id': _home},
              'refs': [
                {
                  'network_id': '$_home:$_one',
                  'hosted_here': true,
                  'label': 'Pézenas',
                  'status': 'active',
                  'freshness': 'local',
                  'is_default': false,
                  'is_favorite': false,
                  'audience_fields': <String>[],
                },
              ],
            });
      final router = await pumpMeApp(
        tester,
        workspace: twoSpaces(),
        me: me,
        size: size,
        accountActivity: FakeAccountActivityRepository()
          ..financeOverview = FinanceOverview(
            invoices: [
              invoice('a', ws: 'One', due: DateTime(2020), total: 123456789),
              invoice('b', ws: 'Two', currency: 'CHF', due: DateTime(2020), total: 123456789),
              invoice('c', ws: 'Three', currency: 'USD'),
            ],
          ),
        extraOverrides: [
          newMe(),
          localeStoreProvider.overrideWithValue(InMemoryLocaleStore()..languageCode = 'de'),
        ],
      );
      await goTo(tester, router, '/me/spaces');
      if (_key('my-spaces-search').evaluate().isEmpty) await _tap(tester, 'my-spaces-search-open');
      await tester.enterText(_key('my-spaces-search'), 'zeta');
      await tester.pumpAndSettle();
      _fits(tester, 'my-spaces-no-match-clear');
      _fits(tester, 'my-spaces-no-match-discover');

      await goTo(tester, router, '/me/data?view=finances');
      if (_key('finances-summary-eye').evaluate().isNotEmpty) await _tap(tester, 'finances-summary-eye');
      expect(find.textContaining('2 überfällig · '), findsOneWidget);
      expect(find.textContaining('Ausgestellt am '), findsOneWidget);
      _fits(tester, 'finances-overdue');

      await goTo(tester, router, '/me/account');
      await _tap(tester, 'me-audience-${VisibilityField.contactChannels.wire}-nobody');
      _fits(tester, 'visibility-contact-known');
    });
  }
}
