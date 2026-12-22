// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setting that names the service a hired room is invoiced as (showSettingServiceSheet): it is picked by its name and never typed, its id is
// saved, and one that is no longer on offer is said to be gone.
import 'package:deskilo/core/demo/data/settings_repository.dart';
import 'package:deskilo/core/instance/settings_bundle_asset.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/workspace/domain/setting_service.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setting_service_sheet.dart';
import 'package:deskilo/features/workspace/presentation/widgets/settings_editor.dart';
import 'package:deskilo/features/workspace/providers/setting_services_provider.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _en = AppLocalizationsEn();

const SettingService _hire = (id: 'aaaaaaaa-0000-4000-8000-000000000001', name: 'Room hire');
const SettingService _yoga = (id: 'bbbbbbbb-0000-4000-8000-000000000002', name: 'Yoga');
const _key = 'setting-edit-$settingKeyRoomHireService';

final _definition = SettingDefinition(
  key: settingKeyRoomHireService,
  type: SettingType.text,
  defaultValue: '',
  max: 40,
  group: 'business',
  scopes: {SettingScope.workspace},
  editPermission: 'workspaceSettings',
);

void main() {
  test('what the setting says: none chosen, the service it names, or that it is gone', () {
    expect(serviceSettingText(_en, '', [_hire, _yoga]), _en.settingServiceNone);
    expect(serviceSettingText(_en, _hire.id.toUpperCase(), [_hire, _yoga]), 'Room hire');
    expect(serviceSettingText(_en, _hire.id, [_yoga]), _en.settingServiceGone);
  });

  testWidgets('the owner picks the service from a list and the setting saves its id', (tester) async {
    final store = FakeSettingsRepository([_definition]);
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((ref) => Stream.value('u1')),
          settingsRepositoryProvider.overrideWithValue(store),
          settingServicesProvider.overrideWith((ref, _) async => const [_hire, _yoga]),
          settingsBundleLoaderProvider.overrideWithValue(() async => [_definition]),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('en'),
          home: Scaffold(
            body: SingleChildScrollView(child: SettingsEditor(scope: SettingScope.workspace, workspaceId: 'ws-1', canEdit: true)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining(_en.settingServiceNone), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey(_key)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('setting-value')), findsNothing, reason: 'a service is picked, never typed');
    await tester.tap(find.byKey(const ValueKey('setting-service-save')));
    await tester.pumpAndSettle();
    expect(store.writes, isEmpty, reason: 'nothing is chosen yet');
    await tester.tap(find.byKey(const ValueKey('setting-service')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Room hire').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('setting-service-save')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect((store.writes.last.key, store.writes.last.value), (settingKeyRoomHireService, _hire.id));
    expect(find.textContaining('Room hire'), findsWidgets);
  });
}
