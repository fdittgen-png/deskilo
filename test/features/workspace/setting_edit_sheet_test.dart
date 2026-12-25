// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet that changes one setting, on its own: the hint, a value out of bounds refused before anything is sent, and
// the answer once it is saved.
import 'package:deskilo/core/demo/data/settings_repository.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setting_edit_sheet.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A number of days with bounds, as the registry defines one.
final _days = SettingDefinition(
  key: 'dunning.first_after_days',
  type: SettingType.integer,
  defaultValue: 14,
  min: 1,
  max: 365,
  unit: 'days',
  group: 'dunning',
  scopes: const {SettingScope.workspace},
  editPermission: 'workspaceSettings',
);

void main() {
  testWidgets('the sheet of one setting says its hint, refuses a value out of bounds, then answers that it saved', (tester) async {
    final store = FakeSettingsRepository([_days]);
    bool? answer;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authStateProvider.overrideWith((ref) => Stream.value('u1')),
        settingsRepositoryProvider.overrideWithValue(store),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => TextButton(
              onPressed: () async => answer = await SettingEditSheet.open(
                context,
                ref,
                definition: _days,
                workspaceId: 'ws-1',
                current: 14,
                about: const Text('Why it matters here'),
              ),
              child: const Text('Change'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    expect(find.text('Why it matters here'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('setting-value')), '900');
    await tester.tap(find.byKey(const ValueKey('setting-save')));
    await tester.pumpAndSettle();
    expect(store.writes, isEmpty);
    expect(answer, isNull);
    await tester.enterText(find.byKey(const ValueKey('setting-value')), '20');
    await tester.tap(find.byKey(const ValueKey('setting-save')));
    await tester.pumpAndSettle();
    expect((store.writes.single.key, store.writes.single.value, answer), (_days.key, 20, true));
  });
}
