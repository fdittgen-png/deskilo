// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of the settings values: every value has its section, the technical ones last; the list of the sections first
// on a phone and a tablet, beside the section at the desk; the filter over all sections; a value changed from Configure
// workspace in three taps.
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/workspace/presentation/setting_sections.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/settings_values_screen.dart';

final _en = AppLocalizationsEn();
const _filter = ValueKey('setting-values-filter');

/// The row of section [s] in the list.
Finder _section(SettingSection s) => find.byKey(ValueKey('setting-values-section-${s.name}'));

/// The row of the value [key].
Finder _value(String key) => find.byKey(ValueKey('setting-$key'));

/// A few frames: a page or a task has opened.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  test('every setting of the registry has its section, and the technical ones are what only tunes the program', () {
    expect(SettingSection.values.last, SettingSection.technical);
    final ofBusiness = [for (final d in shippedSettings()) if (d.allows(SettingScope.workspace)) d];
    final by = {for (final s in SettingSection.values) s: [for (final d in ofBusiness) if (settingSectionOf(d) == s) d.key]};
    expect({for (final keys in by.values) ...keys}, {for (final d in ofBusiness) d.key});
    expect(by.values.where((keys) => keys.isEmpty), isEmpty, reason: 'no section of a business but Goods waits empty');
    expect(by[SettingSection.technical], hasLength(14));
    expect(by[SettingSection.security], contains('security.badge_workspace_failure_limit'));
    for (final d in shippedSettings()) {
      final prefix = d.key.split('.').first;
      if (!d.allows(SettingScope.workspace) && {'apps', 'trace', 'federation', 'identity'}.contains(prefix)) {
        expect(settingSectionOf(d), SettingSection.technical, reason: d.key);
      }
    }
  });

  test('a setting this app does not know goes by its group and is not lost', () {
    SettingSection of(String group) => settingSectionOf(SettingDefinition(
      key: 'novelty.size',
      type: SettingType.integer,
      defaultValue: 1,
      group: group,
      scopes: {SettingScope.workspace},
      editPermission: 'workspaceSettings',
    ));
    expect(of('kpi'), SettingSection.reports);
    expect(of('a group of tomorrow'), SettingSection.business);
  });

  for (final width in [390.0, 768.0]) {
    testWidgets('at ${width.toInt()} the sections are the page; one stands alone, and back leads to the list', (tester) async {
      await pumpSettingsValues(tester, size: Size(width, 900));
      for (final s in SettingSection.values) {
        expect(_section(s), findsOneWidget, reason: s.name);
      }
      expect(_value('dunning.first_after_days'), findsNothing);
      await tester.tap(_section(SettingSection.money));
      await _frames(tester);
      expect(find.widgetWithText(AppBar, _en.settingSectionMoney), findsOneWidget);
      expect(_value('dunning.first_after_days'), findsOneWidget);
      expect(_value('booking.walk_up_window_minutes'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('setting-values-back')));
      await _frames(tester);
      expect(_section(SettingSection.money), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('at 1440 the list stands beside the first section, and a value on the line of a short name', (tester) async {
    await pumpSettingsValues(tester, size: const Size(1440, 900));
    expect(_section(SettingSection.technical), findsOneWidget);
    expect(_value('dunning.first_after_days'), findsOneWidget);
    Rect text(String key, int at) =>
        tester.getRect(find.descendant(of: _value(key), matching: find.byType(Text)).at(at));
    const short = 'sales.partial_delivery', long = 'dunning.first_after_days';
    expect(text(short, 0).top, text(short, 1).top);
    expect(text(short, 0).right, lessThan(text(short, 1).left));
    expect(text(long, 1).top, greaterThanOrEqualTo(text(long, 0).bottom), reason: 'too long for one line: the value under the name');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the filter finds across the sections, Technical too, says when it finds nothing, and gives the list back', (
    tester,
  ) async {
    await pumpSettingsValues(tester);
    await tester.enterText(find.byKey(_filter), 'technical');
    await _frames(tester);
    expect(_value('bi.report_max_bytes'), findsOneWidget);
    expect(find.text(_en.settingSectionTechnical), findsOneWidget);
    await tester.enterText(find.byKey(_filter), 'zzqq');
    await _frames(tester);
    expect(find.text(_en.settingsNoMatch('zzqq')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await _frames(tester);
    expect(_section(SettingSection.money), findsOneWidget);
  });

  testWidgets('the goods of a business lead to the page of the stock settings', (tester) async {
    await pumpSettingsValues(tester);
    await tester.tap(_section(SettingSection.goods));
    await _frames(tester);
    expect(find.byKey(const ValueKey('settings-stock-open')), findsOneWidget);
    expect(_value('stock.allow_negative'), findsNothing);
  });

  testWidgets('on a phone the task of a value is three taps from the section Business, and it saves', (tester) async {
    final store = await pumpSettingsValues(tester, path: '/workspace-settings?section=business');
    final row = find.byKey(const Key('workspaceSettingsConfigurable'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await _frames(tester);
    await tester.tap(_section(SettingSection.money));
    await _frames(tester);
    await tester.ensureVisible(_value('dunning.first_after_days'));
    await tester.tap(_value('dunning.first_after_days'));
    await _frames(tester);
    await tester.enterText(find.byKey(const ValueKey('setting-value')), '21');
    await tester.tap(find.byKey(const ValueKey('setting-save')));
    await _frames(tester);
    expect(store.writes.single.value, 21);
    expect(find.descendant(of: _value('dunning.first_after_days'), matching: find.text('21 days')), findsOneWidget);
  });

  testWidgets('the values of the installation are its operator\'s, and are saved for no business', (tester) async {
    final store = await pumpSettingsValues(tester, path: '/installation/settings', size: const Size(390, 9000), operator: true);
    await tester.tap(_section(SettingSection.technical));
    await _frames(tester);
    final d = shippedSettings().firstWhere((d) => d.key.startsWith('apps.') && d.type == SettingType.boolean && d.editable);
    await tester.tap(_value(d.key));
    await _frames(tester);
    await tester.tap(find.byType(Switch).last);
    await _frames(tester);
    await tester.tap(find.byKey(const ValueKey('setting-save')));
    await _frames(tester);
    expect((store.writes.single.key, store.writes.single.workspaceId), (d.key, null));
  });

  testWidgets('anybody else reads that only the operator sees them', (tester) async {
    await pumpSettingsValues(tester, path: '/installation/settings');
    expect(find.text(_en.settingsInstallationOnly), findsOneWidget);
    expect(find.byKey(_filter), findsNothing);
  });
}
