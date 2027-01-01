// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2484 -- the generic settings editor and the proof setting. The editor
// shows each setting with its unit, bounds, origin and floor, refuses an
// out-of-range value before sending it, saves a new version and shows the
// history; a guardrail is read-only with its reason. The proof: the dunning
// delay comes from the registry, so changing the setting changes the next
// reminder, and the stored rules no longer decide it.
import 'dart:async';

import 'package:deskilo/core/demo/data/settings_repository.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart' show appFormatProvider;
import 'package:deskilo/core/instance/settings_bundle_asset.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/screens/roles_screen_labels.dart';
import 'package:deskilo/features/workspace/presentation/setting_sections.dart';
import 'package:deskilo/features/workspace/presentation/setting_value_text.dart';
import 'package:deskilo/features/workspace/presentation/settings_labels.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setting_about.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setting_row.dart';
import 'package:deskilo/features/workspace/presentation/widgets/settings_editor.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../../helpers/screens/settings_values_screen.dart';

final _days = SettingDefinition(
  key: 'dunning.first_after_days',
  type: SettingType.integer,
  defaultValue: 14,
  min: 1,
  max: 365,
  unit: 'days',
  group: 'dunning',
  scopes: {SettingScope.platform, SettingScope.workspace},
  editPermission: 'workspaceSettings',
);

final _guardrail = SettingDefinition(
  key: 'security.max_pin_length',
  type: SettingType.integer,
  defaultValue: 8,
  unit: 'digits',
  group: 'security',
  scopes: {SettingScope.workspace},
  editPermission: 'workspaceSettings',
  editable: false,
  note: 'The badge reader accepts at most eight digits.',
);

final _flag = SettingDefinition(
  key: 'dunning.send_copy',
  type: SettingType.boolean,
  defaultValue: false,
  group: 'dunning',
  scopes: {SettingScope.workspace},
  editPermission: 'workspaceSettings',
);

final _mode = SettingDefinition(
  key: 'dunning.mode',
  type: SettingType.choice,
  defaultValue: 'soft',
  choices: ['soft', 'firm'],
  group: 'dunning',
  scopes: {SettingScope.workspace},
  editPermission: 'workspaceSettings',
);

Future<FakeSettingsRepository> _pump(
  WidgetTester tester, {
  bool canEdit = true,
  Set<WorkspacePermission>? held,
  List<SettingDefinition>? defs,
  Object? failWith,
  Locale locale = const Locale('en'),
  Size size = const Size(800, 1600),
}) async {
  final defList = defs ?? [_days];
  final store = FakeSettingsRepository(defList)..failWith = failWith;
  // the window the app reads (MediaQuery), not only the render surface: the task's surface follows its class
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      authStateProvider.overrideWith((ref) => Stream.value('u1')),
      settingsRepositoryProvider.overrideWithValue(store),
      settingsBundleLoaderProvider.overrideWithValue(() async => defList),
      appFormatProvider.overrideWithValue(AppFormat(locale: locale.languageCode, currencyCode: 'EUR')), // #4652
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      home: Scaffold(
        body: SingleChildScrollView(
          child: SettingsEditor(
            scope: SettingScope.workspace,
            workspaceId: 'ws-1',
            canEdit: canEdit,
            held: held,
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return store;
}

/// #4652 -- a count whose value groups its digits.
final _seats = SettingDefinition(
  key: 'booking.max_seats',
  type: SettingType.integer,
  defaultValue: 1500,
  min: 1,
  max: 100000,
  group: 'booking',
  scopes: {SettingScope.workspace},
  editPermission: 'workspaceSettings',
);

final _en = AppLocalizationsEn();

final _scan = SettingDefinition(
  key: 'stock.repeated_scan',
  type: SettingType.choice,
  defaultValue: 'add_one',
  choices: ['add_one', 'ask_quantity'],
  group: 'business',
  scopes: {SettingScope.workspace},
  editPermission: 'workspaceSettings',
);

final _highValue = SettingDefinition(
  key: 'stock.cycle_count_high_value_minor',
  type: SettingType.integer,
  defaultValue: 50000,
  min: 1,
  max: 100000000,
  unit: 'currency units',
  group: 'business',
  scopes: {SettingScope.workspace},
  editPermission: 'workspaceSettings',
);

/// A share whose unit only its key says, as the registry ships the largest discount on an order.
final _share = SettingDefinition(
  key: 'sales.max_order_discount_percent',
  type: SettingType.integer,
  defaultValue: 10,
  min: 0,
  max: 100,
  group: 'billing',
  scopes: {SettingScope.workspace},
  editPermission: 'workspaceSettings',
);

/// A task opening: a few bounded frames, never an open-ended settle (#4660).
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  // #4652 -- a rule's value in the reader's words: yes or no, and a number as they write it
  for (final (code, no) in const [('en', 'No'), ('fr', 'Non'), ('de', 'Nein'), ('es', 'No'), ('it', 'No')]) {
    testWidgets('in $code a yes/no rule reads $no and a number is written as the reader writes it', (tester) async {
      await _pump(tester, defs: [_flag, _seats], locale: Locale(code));
      expect(find.text(no), findsOneWidget);
      expect(find.textContaining('false'), findsNothing);
      expect(find.textContaining(NumberFormat.decimalPattern(code).format(1500)), findsOneWidget);
    });
  }

  testWidgets('a setting shows its unit, its bounds, its origin and its value', (tester) async {
    await _pump(tester);
    final row = find.byKey(const ValueKey('setting-dunning.first_after_days'));
    expect(find.descendant(of: row, matching: find.text(settingLabel(_en, _days.key))), findsOneWidget);
    expect(find.descendant(of: row, matching: find.text('14 days')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.byType(IconButton)), findsNothing);
    await tester.tap(row);
    await _frames(tester);
    expect(find.textContaining('Between 1 and 365 days'), findsOneWidget);
    expect(find.textContaining('Built-in default'), findsOneWidget);
    expect(find.text(_en.settingEarlierValues), findsOneWidget);
  });

  testWidgets('an out-of-range value is refused before anything is sent; a valid one is saved',
      (tester) async {
    final store = await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('setting-dunning.first_after_days')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('setting-value')), '0');
    await tester.tap(find.byKey(const ValueKey('setting-save')));
    await tester.pumpAndSettle();
    expect(find.text('Below the minimum'), findsOneWidget);
    expect(store.writes, isEmpty);

    await tester.enterText(find.byKey(const ValueKey('setting-value')), '30');
    await tester.tap(find.byKey(const ValueKey('setting-save')));
    await tester.pumpAndSettle();
    expect(store.writes.single.value, 30);
    expect(store.writes.single.workspaceId, 'ws-1');
    expect(find.text('30 days'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('setting-dunning.first_after_days')));
    await _frames(tester);
    expect(find.textContaining('Set for this workspace'), findsOneWidget);
  });

  testWidgets('a yes/no setting is a switch and an enum a choice among its own choices (#4501)', (tester) async {
    final store = await _pump(tester, defs: [_flag, _mode]);
    await tester.tap(find.byKey(const ValueKey('setting-dunning.send_copy')));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(Switch), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget, reason: 'only the note is typed');
    await tester.tap(find.byType(Switch));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('setting-save')));
    await tester.pump(const Duration(seconds: 1));
    expect(store.writes.single.value, true);

    await tester.tap(find.byKey(const ValueKey('setting-dunning.mode')));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('setting-value')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('setting-value')));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('firm').last);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('setting-save')));
    await tester.pump(const Duration(seconds: 1));
    expect(store.writes.last.value, 'firm');
  });

  // #5061 -- a choice by its name, never its code; one this app does not name stays as it is stored
  testWidgets('a choice is shown and offered by its name, and saved by its code', (tester) async {
    final store = await _pump(tester, defs: [_scan, _mode]);
    expect(find.text(_en.settingChoiceStockRepeatedScanAddOne), findsOneWidget);
    expect(find.textContaining('add_one'), findsNothing);
    expect(find.text('soft'), findsOneWidget, reason: 'a choice this app does not name');
    await tester.tap(find.byKey(const ValueKey('setting-stock.repeated_scan')));
    await _frames(tester);
    await tester.tap(find.byKey(const ValueKey('setting-value')));
    await _frames(tester);
    expect(find.text('ask_quantity'), findsNothing);
    await tester.tap(find.text(_en.settingChoiceStockRepeatedScanAskQuantity).last);
    await _frames(tester);
    await tester.tap(find.byKey(const ValueKey('setting-save')));
    await _frames(tester);
    expect(store.writes.single.value, 'ask_quantity');
    expect(find.text(_en.settingChoiceStockRepeatedScanAskQuantity), findsOneWidget);
  });

  // #5061 -- an amount kept in minor units reads as money in the business's currency, its bounds too
  testWidgets('an amount in minor units is shown as money, and typed as before', (tester) async {
    final store = await _pump(tester, defs: [_highValue]);
    expect(find.text('€500.00'), findsOneWidget);
    expect(find.textContaining(_en.settingUnitCurrencyUnits(2)), findsNothing);
    await tester.tap(find.byKey(const ValueKey('setting-stock.cycle_count_high_value_minor')));
    await _frames(tester);
    expect(find.textContaining('Between €0.01 and €1,000,000.00'), findsOneWidget);
    expect(find.textContaining('€500.00'), findsWidgets, reason: 'the typed figure is said as money');
    await tester.enterText(find.byKey(const ValueKey('setting-value')), '1250');
    await _frames(tester);
    expect(find.textContaining('€12.50'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('setting-save')));
    await _frames(tester);
    expect(store.writes.single.value, 1250, reason: 'the stored value is still in minor units');
    expect(find.text('€12.50'), findsOneWidget);
  });

  testWidgets('the history lists the versions, the closed one included', (tester) async {
    await _pump(tester);
    for (final v in ['21', '30']) {
      await tester.tap(find.byKey(const ValueKey('setting-dunning.first_after_days')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('setting-value')), v);
      await tester.tap(find.byKey(const ValueKey('setting-save')));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const ValueKey('setting-dunning.first_after_days')));
    await _frames(tester);
    await tester.tap(find.byKey(const ValueKey('setting-history-dunning.first_after_days')));
    await _frames(tester);
    expect(find.textContaining('30 days'), findsWidgets);
    expect(find.textContaining('21 days'), findsOneWidget);
    expect(find.textContaining('until'), findsOneWidget);
  });

  // #4660 -- a rule's history is a task: a sheet on a phone, a side panel at the desk
  for (final (size, surface) in const [(Size(390, 844), 'task-sheet'), (Size(1440, 900), 'task-side-panel')]) {
    testWidgets('at ${size.width.toInt()} wide a rule\'s history opens as the $surface', (tester) async {
      await _pump(tester, size: size);
      await tester.tap(find.byKey(const ValueKey('setting-dunning.first_after_days')));
      await _frames(tester);
      await tester.tap(find.byKey(const ValueKey('setting-history-dunning.first_after_days')));
      await _frames(tester);
      expect(find.byKey(ValueKey(surface)), findsWidgets);
      expect(find.text(_en.settingHistoryEmpty), findsOneWidget);
    });
  }

  // a value with no earlier version, and a value that is only read, each opened by itself
  testWidgets('the earlier values and the value to read stand in tasks of their own', (tester) async {
    await _pump(tester);
    final at = tester.element(find.byType(SettingRow));
    final set = tester.widget<SettingRow>(find.byType(SettingRow)).set;
    unawaited(SettingAbout.openHistory(at, at as WidgetRef, definition: _days, workspaceId: 'ws-1'));
    await _frames(tester);
    expect(find.text(_en.settingHistoryEmpty), findsOneWidget);
    Navigator.of(tester.element(find.text(_en.settingHistoryEmpty))).pop();
    await _frames(tester);
    final about = SettingAbout(definition: _days, set: set, workspaceId: 'ws-1', range: true);
    unawaited(showSettingToRead(at, about: about, value: '14 days'));
    await _frames(tester);
    expect(find.byKey(const ValueKey('setting-read-dunning.first_after_days')), findsOneWidget);
    expect(find.text('Between 1 and 365 days'), findsOneWidget);
  });

  testWidgets('a guardrail is shown with its reason and cannot be edited', (tester) async {
    await _pump(tester, defs: [_days, _guardrail]);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('setting-security.max_pin_length')));
    await _frames(tester);
    expect(find.textContaining('The badge reader accepts at most eight digits.'), findsOneWidget);
    expect(find.byKey(const ValueKey('setting-value')), findsNothing);
  });

  testWidgets('someone without the permission reads the value and is given no field', (tester) async {
    await _pump(tester, canEdit: false);
    expect(find.text('14 days'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('setting-dunning.first_after_days')));
    await _frames(tester);
    expect(find.text('Between 1 and 365 days'), findsOneWidget);
    expect(find.byKey(const ValueKey('setting-value')), findsNothing);
  });

  // #4655 -- each setting is offered to who holds its own right, as the server asks; the others say which right.
  testWidgets('a setting another right changes says which, and its own right is offered', (tester) async {
    final counted = SettingDefinition(
      key: 'stock.expiry_horizon_days',
      type: SettingType.integer,
      defaultValue: 30,
      min: 1,
      max: 365,
      unit: 'days',
      group: 'business',
      scopes: {SettingScope.workspace},
      editPermission: 'manageStock',
    );
    await _pump(tester, held: {WorkspacePermission.manageStock}, defs: [_days, counted]);
    await tester.tap(find.byKey(const ValueKey('setting-stock.expiry_horizon_days')));
    await _frames(tester);
    expect(find.byKey(const ValueKey('setting-value')), findsOneWidget);
    Navigator.of(tester.element(find.byKey(const ValueKey('setting-value')))).pop();
    await _frames(tester);
    await tester.tap(find.byKey(const ValueKey('setting-dunning.first_after_days')));
    await _frames(tester);
    expect(find.byKey(const ValueKey('setting-value')), findsNothing);
    final right = permissionLabel(AppLocalizationsEn(), WorkspacePermission.workspaceSettings);
    expect(find.textContaining('Changed by whoever holds the right: $right'), findsOneWidget,
        reason: 'the withheld edit says why');
  });

  testWidgets('with the server away the bundled defaults show and nothing can be changed',
      (tester) async {
    await _pump(tester, failWith: Exception('offline'));
    expect(find.textContaining('built-in defaults'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('setting-dunning.first_after_days')));
    await _frames(tester);
    expect(find.byKey(const ValueKey('setting-value')), findsNothing);
  });

  testWidgets('the filter approve leaves only the values about approval', (tester) async {
    final registry = shippedSettings();
    await pumpSettingsValues(tester, size: const Size(390, 6000));
    await tester.enterText(find.byKey(const ValueKey('setting-values-filter')), 'approve');
    await _frames(tester);
    final keys = {for (final row in tester.widgetList<SettingRow>(find.byType(SettingRow))) row.definition.key};
    expect(keys, contains('purchase.single_approval_below_units'));
    expect(keys.length, lessThan(12));
    for (final d in registry.where((d) => keys.contains(d.key))) {
      final said = [settingLabel(_en, d.key), ...settingSearchTexts(_en, d)].join(' ').toLowerCase();
      expect(said, contains('approve'), reason: d.key);
    }
  });

  test('outside Technical no name speaks the language of the program', () {
    final program = RegExp(r'\b(batch|rows|horizon|budget|attempts?|currency units)\b', caseSensitive: false);
    expect(
      [
        for (final d in shippedSettings())
          if (settingSectionOf(d) != SettingSection.technical && program.hasMatch(settingLabel(_en, d.key)))
            '${d.key}: ${settingLabel(_en, d.key)}',
      ],
      isEmpty,
    );
  });

  for (final locale in AppLocalizations.supportedLocales) {
    test('in $locale no name ends with a unit in brackets: the value beside it says it', () {
      final l10n = lookupAppLocalizations(locale);
      expect(
        [
          for (final d in shippedSettings())
            if (settingLabel(l10n, d.key).trimRight().endsWith(')')) '${d.key}: ${settingLabel(l10n, d.key)}',
        ],
        isEmpty,
      );
    });
  }

  for (final locale in AppLocalizations.supportedLocales) {
    test('in $locale every choice of a business reads in words, in its row and in its explanation', () {
      final l10n = lookupAppLocalizations(locale);
      // a character of an address, and the amounts a price is rounded to, are shown as they are
      const asStored = {'stock.address_separator', 'stock.price_rounding'};
      final choices = [
        for (final d in shippedSettings())
          if (d.type == SettingType.choice && d.allows(SettingScope.workspace) && !asStored.contains(d.key))
            for (final c in d.choices) (d.key, c),
      ];
      expect(choices.length, greaterThan(60));
      expect([for (final (key, c) in choices) if (settingChoiceLabel(l10n, key, c) == c) '$key: $c'], isEmpty);
      // a stored word can be an everyday word too: then the name of the choice has it as well
      bool onlyStored(String key, String c) => c.isNotEmpty && !settingChoiceLabel(l10n, key, c).toLowerCase().contains(c);
      expect(
        [
          for (final (key, c) in choices)
            if (onlyStored(key, c) && RegExp('(^|[ .;])${RegExp.escape(c)} ?[:=]').hasMatch(settingHint(l10n, key) ?? ''))
              '$key: $c',
        ],
        isEmpty,
        reason: 'an explanation speaks of the names a person sees, not of the stored words',
      );
    });
  }

  testWidgets('a share the registry gives no unit says percent beside its value', (tester) async {
    await _pump(tester, defs: [_share]);
    expect(find.text('10 percent'), findsOneWidget);
  });

  test('the proof: the dunning delay is the registry\'s, and changing it moves the next reminder',
      () async {
    final store = FakeSettingsRepository([_days]);
    DunningRules rules(SettingsSet s) => DunningRules.fromJson(
          const {'levels': 3, 'first_after_days': 99},
          settings: s,
        );
    final issued = DateTime(2026, 9);
    int? level(DunningRules r, DateTime now) => dueReminderLevel(
        issuedAt: issued, reminderCount: 0, lastReminderOn: null, rules: r, at: (now: now, today: _day(now)));

    final before = rules(await store.load('ws-1'));
    expect(before.firstAfterDays, 14, reason: 'the stored 99 no longer decides it');
    expect(level(before, DateTime(2026, 9, 10)), isNull);

    await store.setValue(workspaceId: 'ws-1', key: 'dunning.first_after_days', value: 7);
    final after = rules(await store.load('ws-1'));
    expect(after.firstAfterDays, 7);
    expect(level(after, DateTime(2026, 9, 10)), 1, reason: 'the next reminder follows the setting');

    expect(DunningRules.fromJson(const {}), DunningRules.defaults);
  });
}

/// The calendar day of [t], on the test's own calendar.
DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);
