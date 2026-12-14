// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- the owner's choice of how a kept appointment deposit is treated: the country's suggestion is preselected and
// the page says nothing is chosen yet (kept deposits are returned), with the accountant notice; confirming saves the
// treatment as the business's setting; a refused save says so and keeps the pick; a treatment already chosen is shown as
// chosen, and another pick offers to confirm it.
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/workspace/application/settings_commands.dart';
import 'package:deskilo/features/workspace/presentation/widgets/kept_deposit_card.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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

void main() {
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
