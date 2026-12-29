// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An app whose bundle belongs to another version checks no server, and says in the person's language what to do.
import 'package:deskilo/core/instance/instance_bundle.dart';
import 'package:deskilo/core/instance/instance_bundle_asset.dart';
import 'package:deskilo/features/profile/presentation/instance_failure_text.dart';
import 'package:deskilo/features/profile/presentation/screens/new_instance_screen.dart';
import 'package:deskilo/features/profile/presentation/widgets/instance_doctor_panel.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_supabase_management.dart';
import '../../helpers/mock_providers.dart';

/// A bundle of one migration, as the set-up of a server reads it.
const _bundle = '{"schema":[{"name":"0001_a.sql","sql":"create table a();"}],"functions":[]}';

/// Taps the control named [key] and waits for what follows.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    final words = lookupAppLocalizations(locale);

    testWidgets('the check of a server names the way out in ${locale.languageCode}', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            instanceDoctorRunnerProvider.overrideWithValue(
              (api, ref) async => throw const InstanceBundleUnusable('the bundle ends at migration 1'),
            ),
          ],
          child: MaterialApp(
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SingleChildScrollView(
                child: InstanceDoctorPanel(api: FakeSupabaseManagement(), projectRef: 'abc'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('instance-doctor-run')));
      await tester.pumpAndSettle();
      expect(find.text(words.instanceBundleUnusable), findsOneWidget);
    });
  }

  testWidgets('without the right bundle nothing is installed; with it the same button goes on', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = FakeSupabaseManagement()..readyAfterPolls = 1;
    var carried = '{"placeholder": "instance-bundle"}';
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(),
          supabaseManagementFactoryProvider.overrideWithValue((_) => api),
          instanceBundleLoaderProvider.overrideWithValue(() async => parseInstanceBundle(carried)),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: NewInstanceScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('instance-token')), 'sbp_token');
    await _tap(tester, 'instance-check-token');
    await _tap(tester, 'wizard-next');
    await tester.enterText(find.byKey(const ValueKey('instance-project-name')), 'P');
    await tester.pumpAndSettle();
    await _tap(tester, 'instance-create-project');
    await _tap(tester, 'wizard-next');
    await _tap(tester, 'instance-install-schema');
    expect(find.textContaining('Install the newest version of the app'), findsOneWidget);
    expect(api.recorded, isEmpty);

    carried = _bundle;
    await _tap(tester, 'instance-install-schema');
    expect(find.byKey(const ValueKey('instance-error')), findsNothing);
    expect(api.recorded.values.single, ['0001']);
  });

  test('any other failure keeps its own words', () {
    final words = lookupAppLocalizations(const Locale('en'));
    expect(instanceFailureText(words, 'no network'), 'no network');
  });
}
