// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5230 -- the counter readiness and the settings editor below it read ONE declaration (`counter.fiscal_obligation`):
// the French Demo till's declared case `none` shows as "no fiscal register obligation" in both, by name and never as its
// code; the registry default `register_required` shows as required in both; a change is read again when the sheet opens.
// #5229 -- the actionable summary comes first and the legal basis and proof are collapsed; the settings say they are the
// whole business's; a French business does not see the German TSE cutoff and a German one does not see the French
// journal's fiscal year; each History and Change button names its setting; a member without the settings right is
// offered no Change. Phone 390 and desk 1636, as the issues state.
import 'package:deskilo/app/till_wiring.dart' show counterSettingsEditorFromApp;
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/settings_repository.dart';
import 'package:deskilo/core/instance/settings_bundle_asset.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/presentation/counter_readiness_panel.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/settings_labels.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_core_providers.dart' show myPermissionsProvider;
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncValue;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

SettingDefinition _def(String key, SettingType type, Object value, {List<String> choices = const []}) => SettingDefinition(
  key: key,
  type: type,
  defaultValue: value,
  choices: choices,
  group: 'counter',
  scopes: {SettingScope.workspace},
  editPermission: 'workspaceSettings',
);

final _defs = [
  _def('counter.fiscal_obligation', SettingType.choice, 'register_required', choices: ['none', 'register_required']),
  _def('counter.fiscal_year_start_month', SettingType.integer, 1),
  _def('counter.tse_outage_cutoff_hours', SettingType.integer, 48),
  _def('counter.layout_max_cells', SettingType.integer, 200),
];

Future<FakeSettingsRepository> _open(
  WidgetTester tester,
  Size size, {
  String country = 'FR',
  String? declared,
  Set<WorkspacePermission> rights = const {WorkspacePermission.workspaceSettings},
}) async {
  final store = FakeSettingsRepository(_defs);
  if (declared != null) await store.setValue(workspaceId: 'ws-1', key: 'counter.fiscal_obligation', value: declared);
  final till = DemoTill(country: country, currency: 'EUR', vatPercent: 20)
    ..declaration = ((ws) async => '${(await store.load(ws)).effective['counter.fiscal_obligation']}');
  await pumpApp(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          key: const ValueKey('open'),
          onPressed: () => showCounterReadinessSheet(context, workspaceId: 'ws-1', keys: ValueNotifier(const AsyncValue.data([TillKey(id: 'a', name: 'Mug', unit: 'piece')]))),
          child: const Text('open'),
        ),
      ),
    ),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      authStateProvider.overrideWith((ref) => Stream.value('u1')),
      settingsRepositoryProvider.overrideWithValue(store),
      settingsBundleLoaderProvider.overrideWithValue(() async => _defs),
      tillPortProvider.overrideWithValue(till),
      myPermissionsProvider.overrideWithValue(rights),
      counterSettingsEditorFromApp,
    ],
  );
  await tester.tap(find.byKey(const ValueKey('open')));
  await tester.pumpAndSettle();
  return store;
}

Finder _setting(String key) => find.byKey(ValueKey('setting-$key'));

Future<void> _scrollTo(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(f, 200, scrollable: find.descendant(
    of: find.byKey(const ValueKey('counter-readiness-sheet')),
    matching: find.byType(Scrollable),
  ).first);
  await tester.pumpAndSettle();
}

void main() {
  for (final size in const [Size(390, 844), Size(1636, 1000)]) {
    group('at ${size.width.toInt()}', () {
      testWidgets('#5230 the declared case none reads the same in the readiness and in the settings', (tester) async {
        await _open(tester, size, declared: 'none');
        expect(find.text(_en.tillReadinessCase('FR', _en.tillDeclarationNone)), findsOneWidget);
        expect(find.byKey(const ValueKey('counter-readiness-summary-ready')), findsOneWidget);
        await _scrollTo(tester, _setting('counter.fiscal_obligation'));
        expect(find.text(_en.settingChoiceCounterFiscalObligationNone), findsOneWidget);
        expect(find.textContaining('register_required'), findsNothing);
        expect(find.textContaining('Now: none'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('#5230 the registry default register_required is required in both, and the till is not ready', (tester) async {
        await _open(tester, size);
        expect(find.text(_en.tillReadinessCase('FR', _en.tillDeclarationRegister)), findsOneWidget);
        expect(find.byKey(const ValueKey('counter-readiness-summary-blocked')), findsOneWidget);
        expect(find.byKey(const ValueKey('counter-readiness-issue_receipt-unavailable')), findsOneWidget);
        await _scrollTo(tester, _setting('counter.fiscal_obligation'));
        expect(find.text(_en.settingChoiceCounterFiscalObligationRegister), findsOneWidget);
        expect(find.textContaining('register_required'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('#5230 a change of the declaration is read again when the sheet opens again', (tester) async {
        final store = await _open(tester, size, declared: 'none');
        expect(find.text(_en.tillReadinessCase('FR', _en.tillDeclarationNone)), findsOneWidget);
        await store.setValue(workspaceId: 'ws-1', key: 'counter.fiscal_obligation', value: 'register_required');
        await tester.tapAt(const Offset(5, 5)); // close the sheet: closing reads the readiness again
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('open')));
        await tester.pumpAndSettle();
        expect(find.text(_en.tillReadinessCase('FR', _en.tillDeclarationRegister)), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('#5229 the proof is collapsed under the summary, and opens on demand', (tester) async {
        await _open(tester, size, declared: 'none');
        expect(find.textContaining('pgTAP'), findsNothing);
        expect(find.text(_en.tillReadinessUnconfirmed), findsNothing);
        await tester.tap(find.text(_en.tillReadinessEvidenceTitle));
        await tester.pumpAndSettle();
        expect(find.textContaining('pgTAP 520'), findsOneWidget);
        expect(find.text(_en.tillReadinessUnconfirmed), findsNWidgets(3));
        expect(tester.takeException(), isNull);
      });

      testWidgets('#5229 a French business: whole-business settings, no German TSE cutoff, rows named', (tester) async {
        await _open(tester, size, declared: 'none');
        await _scrollTo(tester, find.byKey(const ValueKey('counter-readiness-settings-scope')));
        expect(find.text(_en.tillReadinessSettingsScope), findsOneWidget);
        await _scrollTo(tester, _setting('counter.layout_max_cells'));
        expect(_setting('counter.fiscal_year_start_month'), findsOneWidget);
        expect(_setting('counter.tse_outage_cutoff_hours'), findsNothing);
        final label = settingLabel(_en, 'counter.layout_max_cells');
        expect(find.descendant(of: _setting('counter.layout_max_cells'), matching: find.text(label)), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('#5229 a German business sees its TSE cutoff and not the French journal year', (tester) async {
        await _open(tester, size, country: 'DE', declared: 'none');
        await _scrollTo(tester, _setting('counter.tse_outage_cutoff_hours'));
        expect(_setting('counter.fiscal_year_start_month'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('#5229 a member without the settings right reads the settings and is offered no Change', (tester) async {
        await _open(tester, size, declared: 'none', rights: const {});
        await _scrollTo(tester, _setting('counter.layout_max_cells'));
        await tester.ensureVisible(_setting('counter.layout_max_cells'));
        await tester.tap(_setting('counter.layout_max_cells'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('setting-read-counter.layout_max_cells')), findsOneWidget);
        expect(find.byKey(const ValueKey('setting-value')), findsNothing);
        expect(tester.takeException(), isNull);
      });
    });
  }

  test('#5229 the settings of one country are hidden from another, none before the country is read', () {
    expect(counterSettingsNotFor('FR'), {'counter.tse_outage_cutoff_hours'});
    expect(counterSettingsNotFor('DE'), {'counter.fiscal_year_start_month'});
    expect(counterSettingsNotFor('ES'), {'counter.tse_outage_cutoff_hours', 'counter.fiscal_year_start_month'});
    expect(counterSettingsNotFor(null), isEmpty);
    expect(counterSettingsNotFor(''), isEmpty);
  });
}
