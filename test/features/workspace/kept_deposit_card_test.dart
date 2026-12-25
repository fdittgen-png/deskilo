// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- the owner's choice of how a kept appointment deposit is treated: the country's suggestion is preselected and
// the page says nothing is chosen yet (kept deposits are returned), with the accountant notice; confirming saves the
// treatment as the business's setting; a refused save says so and keeps the pick; a treatment already chosen is shown as
// chosen, and another pick offers to confirm it.
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/workspace/application/settings_commands.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/screens/settings_values_screen.dart';
import 'package:deskilo/features/workspace/presentation/widgets/kept_deposit_card.dart';
import 'package:deskilo/features/workspace/providers/service_deposits_provider.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

const _key = 'sessions.kept_deposit_treatment';

class _Admin implements SettingsAdmin {
  _Admin({this.refuse = false});

  final bool refuse;
  final List<Object> saved = [];

  @override
  Future<void> setValue({String? workspaceId, required String key, required Object value, String note = ''}) async {
    if (refuse) throw StateError('not allowed to change this setting');
    saved.add(value);
  }
}

SettingsSet _settings(String stored) {
  final d = SettingDefinition(
    key: _key,
    type: SettingType.choice,
    defaultValue: '',
    group: 'business',
    scopes: {SettingScope.workspace},
    editPermission: 'workspaceSettings',
    choices: const ['', 'kept_invoiced', 'indemnity', 'returned'],
  );
  return SettingsSet({_key: d}, {_key: stored}, revision: 'r-$stored');
}

Future<void> _pump(WidgetTester tester, _Admin admin, {String stored = '', String suggested = 'indemnity'}) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      settingsSetProvider('ws-1').overrideWith((ref) async => _settings(stored)),
      settingsCommandsProvider.overrideWithValue(SettingsCommands(admin)),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: KeptDepositCard(workspaceId: 'ws-1', suggested: suggested))),
    ),
  ));
  await tester.pumpAndSettle();
}

ChoiceChip _chip(WidgetTester tester, String t) => tester.widget<ChoiceChip>(find.byKey(ValueKey('kept-deposit-$t')));

/// The settings of the classes and appointments with the deposit's share [percent], and whether a service asks a deposit
/// of its own.
Future<void> _pumpSettings(WidgetTester tester, {required int percent, required Future<bool> Function() ofService, double width = 800}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final share = SettingDefinition(
    key: 'sessions.appointment_deposit_percent',
    type: SettingType.integer,
    defaultValue: 0,
    min: 0,
    max: 100,
    group: 'business',
    scopes: {SettingScope.workspace},
    editPermission: 'workspaceSettings',
  );
  final set = SettingsSet({..._settings('').definitions, share.key: share}, {_key: '', share.key: percent}, revision: 'r');
  await tester.pumpWidget(ProviderScope(
    retry: (_, _) => null,
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
      settingsSetProvider('ws-1').overrideWith((ref) async => set),
      serviceDepositsProvider.overrideWith((ref) => ofService()),
    ],
    child: const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SettingsValuesScreen(),
    ),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('setting-values-section-sessions')));
  await tester.pumpAndSettle();
}

/// Types [text] in the filter over all sections.
Future<void> _filter(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const ValueKey('setting-values-filter')), text);
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('the choice stands once among the settings while the business asks a deposit, at ${width.toInt()} px', (tester) async {
      await _pumpSettings(tester, percent: 30, ofService: () async => false, width: width);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('kept-deposit-card')), findsOneWidget);
      expect(find.text('Deposits kept on a late cancellation'), findsOneWidget, reason: 'the setting has no second row');
      final share = find.byKey(const ValueKey('setting-sessions.appointment_deposit_percent'));
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('kept-deposit-card'))).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(share).dy),
        reason: 'after the settings that ask for a deposit',
      );
    });
  }

  testWidgets('the filter finds the choice while a deposit is asked, and nothing of it otherwise', (tester) async {
    await _pumpSettings(tester, percent: 30, ofService: () async => false);
    await _filter(tester, 'kept on a late');
    expect(find.byKey(const ValueKey('kept-deposit-card')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _pumpSettings(tester, percent: 0, ofService: () async => false);
    await _filter(tester, 'kept on a late');
    expect(find.byKey(const ValueKey('kept-deposit-card')), findsNothing);
    expect(find.byKey(const ValueKey('setting-values-none')), findsOneWidget);
  });

  testWidgets('without a deposit nothing asks what happens to a kept one', (tester) async {
    await _pumpSettings(tester, percent: 0, ofService: () async => false);
    expect(find.byKey(const ValueKey('kept-deposit-card')), findsNothing);
    expect(find.textContaining('late cancellation'), findsNothing);
  });

  testWidgets('a deposit of one service is enough, and services that could not be read hide nothing', (tester) async {
    await _pumpSettings(tester, percent: 0, ofService: () async => true);
    expect(find.byKey(const ValueKey('kept-deposit-card')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _pumpSettings(tester, percent: 0, ofService: () async => throw StateError('unreachable'));
    expect(find.byKey(const ValueKey('kept-deposit-card')), findsOneWidget);
  });

  testWidgets('the suggestion is preselected, nothing is chosen yet, and confirming saves it', (tester) async {
    final admin = _Admin();
    await _pump(tester, admin);
    expect(_chip(tester, 'indemnity').selected, isTrue);
    expect(find.textContaining('(suggested for your country)'), findsOneWidget);
    expect(find.text('Not chosen yet: a kept deposit is returned.'), findsOneWidget);
    expect(find.textContaining('with your accountant'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('kept-deposit-confirm')));
    await tester.pumpAndSettle();
    expect(admin.saved, ['indemnity']);
  });

  testWidgets('another pick is what is confirmed', (tester) async {
    final admin = _Admin();
    await _pump(tester, admin);
    await tester.tap(find.byKey(const ValueKey('kept-deposit-kept_invoiced')));
    await tester.pumpAndSettle();
    expect(_chip(tester, 'kept_invoiced').selected, isTrue);
    await tester.tap(find.byKey(const ValueKey('kept-deposit-confirm')));
    await tester.pumpAndSettle();
    expect(admin.saved, ['kept_invoiced']);
  });

  testWidgets('a refused save says so and keeps the pick', (tester) async {
    final admin = _Admin(refuse: true);
    await _pump(tester, admin);
    await tester.tap(find.byKey(const ValueKey('kept-deposit-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('The treatment of kept deposits was not saved.'), findsOneWidget);
    expect(find.byKey(const ValueKey('kept-deposit-confirm')), findsOneWidget, reason: 'still to confirm');
    expect(_chip(tester, 'indemnity').selected, isTrue);
  });

  testWidgets('a treatment already chosen is shown as chosen and needs no confirming', (tester) async {
    await _pump(tester, _Admin(), stored: 'returned');
    expect(_chip(tester, 'returned').selected, isTrue);
    expect(find.textContaining('Chosen: Returned by a credit note'), findsOneWidget);
    expect(find.byKey(const ValueKey('kept-deposit-confirm')), findsNothing);
  });
}
