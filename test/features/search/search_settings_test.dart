// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The search finds one value of the business and changes it where the person is: for whoever may change it, in the
// language of the screen, also while single values are switched off; and it finds a function with its state and
// switches it.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/cache/read_retry.dart';
import 'package:deskilo/core/demo/data/settings_repository.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/search/presentation/search_palette.dart';
import 'package:deskilo/features/search/providers/search_providers.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_config_commands.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/setting_place.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/domain/workspace_process.dart';
import 'package:deskilo/features/workspace/presentation/feature_names.dart';
import 'package:deskilo/features/workspace/presentation/search_words.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/settings/seed.dart';
import '../../helpers/mock_providers.dart';

/// The amount below which one person may approve a bill.
const _approve = 'purchase.single_approval_below_units';

/// A value of the whole platform.
const _platform = 'trace.reports_per_hour';

/// The days before the first reminder.
const _reminder = 'dunning.first_after_days';

/// Whether the drawer is counted blind.
const _drawer = 'counter.blind_count';

/// The definitions as the registry holds them.
final _definitions = [
  SettingDefinition(
    key: _approve,
    type: SettingType.integer,
    defaultValue: 0,
    min: 0,
    max: 100000,
    unit: 'currency units',
    group: 'billing',
    scopes: const {SettingScope.workspace},
    editPermission: 'manageBilling',
  ),
  SettingDefinition(
    key: _platform,
    type: SettingType.integer,
    defaultValue: 30,
    min: 1,
    max: 500,
    group: 'limits',
    scopes: const {SettingScope.platform},
    editPermission: 'workspaceSettings',
  ),
  SettingDefinition(
    key: _reminder,
    type: SettingType.integer,
    defaultValue: 14,
    min: 1,
    max: 365,
    unit: 'days',
    group: 'dunning',
    scopes: const {SettingScope.platform, SettingScope.workspace},
    editPermission: 'workspaceSettings',
  ),
  SettingDefinition(
    key: _drawer,
    type: SettingType.boolean,
    defaultValue: true,
    group: 'business',
    scopes: const {SettingScope.workspace},
    editPermission: 'workspaceSettings',
  ),
  SettingDefinition(
    key: settingKeyInvoiceSalePlace,
    type: SettingType.text,
    defaultValue: 'MAIN',
    max: 40,
    unit: 'place code',
    group: 'business',
    scopes: const {SettingScope.workspace},
    editPermission: 'workspaceSettings',
  ),
];

/// The result that is the place goods sold on an invoice leave from.
const _leaving = 'setting:$settingKeyInvoiceSalePlace';

/// The shop floor of the business.
const _shop = StockPlaceConfig(
  id: '3f0c7a52-6d0e-4a5b-9a41-0d2f5b8c1e77',
  revision: 1,
  kind: 'zone',
  code: 'SHOP',
  name: 'Shop floor',
  barcode: null,
  parentId: null,
  active: true,
  virtual: false,
);

/// A stock that has [_shop]. It answers a frame after it was asked, as the server answers later than asked, or not at all.
class _Stock extends Fake implements StockConfigCommands {
  _Stock({this.answers = true});

  final bool answers;

  @override
  Future<List<StockPlaceConfig>> places(String workspaceId) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!answers) throw Exception('no connection');
    return const [_shop];
  }
}

/// The functions whose state a test chooses.
const _switched = {
  WorkspaceFeature.configurableSettings,
  WorkspaceFeature.invoicing,
  WorkspaceFeature.invoiceCreditNotes,
  WorkspaceFeature.guestParticipation,
  WorkspaceFeature.stockManagement,
};

/// The widget with the value key [key].
Finder _k(String key) => find.byKey(ValueKey(key));

/// What a test looks at after the app is up.
typedef _App = ({ProviderContainer c, FakeSettingsRepository settings, FakeWorkspaceRepository workspace});

/// Starts the app in a business with the functions [on], for a person with the rights [rights] (the owner's when null).
Future<_App> _pump(
  WidgetTester tester, {
  Set<WorkspaceFeature> on = const {WorkspaceFeature.configurableSettings},
  Set<WorkspacePermission>? rights,
  bool operator = false,
  Locale? locale,
  _Stock? stock,
  Map<String, Object> stored = const {},
}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (locale != null) {
    tester.platformDispatcher.localesTestValue = [locale];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  }
  final settings = FakeSettingsRepository(_definitions);
  for (final MapEntry(:key, :value) in stored.entries) {
    await settings.setValue(workspaceId: 'ws-1', key: key, value: value);
  }
  final workspace = FakeWorkspaceRepository.withWorkspace(
    // said either way: what nobody chose is on in a test
    featureFlags: {for (final f in _switched) f.name: on.contains(f)},
  )..platformOwner = operator;
  await tester.pumpWidget(
    ProviderScope(
      // a list that cannot be read is given up as soon as in the app
      retry: readRetry,
      overrides: [
        ...standardTestOverrides(workspace: workspace),
        settingsRepositoryProvider.overrideWithValue(settings),
        if (stock != null) stockConfigCommandsProvider.overrideWithValue(stock),
        myPermissionsProvider.overrideWithValue(rights ?? WorkspacePermission.values.toSet()),
        searchScopeProvider.overrideWithValue(
          (account: 'u1', server: 'https://dev', workspace: 'ws-1'),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final c = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  return (c: c, settings: settings, workspace: workspace);
}

/// Opens the search and types [text].
Future<void> _find(WidgetTester tester, String text) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
  await tester.enterText(_k('search-field'), text);
  await tester.pump(searchDebounce);
  await tester.pumpAndSettle();
}

/// Taps the widget [key] and waits for what it opens.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_k(key));
  await tester.tap(_k(key));
  await tester.pumpAndSettle();
}

/// The texts of the result [id], its name first.
List<String> _said(WidgetTester tester, String id) => [
  for (final t in tester.widgetList<Text>(
    find.descendant(of: _k('search-result-$id'), matching: find.byType(Text)),
  ))
    t.data ?? '',
];

/// Where the app is.
String _path(_App app) => app.c.read(routerProvider).routeInformationProvider.value.uri.path;

/// How many settings and how many functions have no everyday words yet. Both may only fall: a new setting or function
/// brings its words (search_words.dart), and whoever adds words to an old one lowers the number.
const _settingsWithout = 165, _functionsWithout = 178;

void main() {
  test('no more settings and functions than before are without everyday words', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final settings = [
      for (final s in liveSettingSeeds)
        if (settingWords(l10n, s.row.key) == null) s.row.key,
    ];
    final functions = [
      for (final f in featureManifest.keys)
        if (!internalCapabilities.containsKey(f) && featureWords(l10n, f) == null) f.name,
    ];
    expect(
      settings.length,
      lessThanOrEqualTo(_settingsWithout),
      reason: 'settings without everyday words:\n${settings.join('\n')}',
    );
    expect(
      functions.length,
      lessThanOrEqualTo(_functionsWithout),
      reason: 'functions without everyday words:\n${functions.join('\n')}',
    );
  });

  testWidgets('"approve" finds the setting with its value and its group for the owner', (tester) async {
    await _pump(tester);
    await _find(tester, 'approve below');
    final said = _said(tester, 'setting:$_approve');
    expect(said.first, contains('One person may approve a bill'));
    expect(said.last, startsWith('0 currency units · '));
  });

  test('how many orders of a connection may wait has its everyday words in every language', () {
    String? words(String language) =>
        settingWords(lookupAppLocalizations(Locale(language)), 'sales.open_orders_per_connection');
    expect(words('en'), contains('too many orders'));
    expect(words('de'), contains('zu viele bestellungen'));
    expect(words('fr'), contains('trop de commandes'));
    expect(words('es'), contains('demasiados pedidos'));
    expect(words('it'), contains('troppi ordini'));
  });

  testWidgets('a member finds nothing for "approve"', (tester) async {
    await _pump(tester, rights: defaultPermissionsFor(PermissionRole.member));
    await _find(tester, 'approve below');
    expect(_k('search-result-setting:$_approve'), findsNothing);
  });

  testWidgets('a value of the platform is found by its operator only', (tester) async {
    await _pump(tester);
    await _find(tester, 'per hour');
    expect(_k('search-result-setting:$_platform'), findsNothing);
  });

  testWidgets('the operator changes a value of the platform', (tester) async {
    final app = await _pump(tester, operator: true, on: const {});
    await _find(tester, 'per hour');
    await _tap(tester, 'search-result-setting:$_platform');
    await tester.enterText(_k('setting-value'), '40');
    await _tap(tester, 'setting-save');
    final written = app.settings.writes.single;
    expect((written.workspaceId, written.key, written.value), (null, _platform, 40));
  });

  testWidgets('the value is changed from the search without leaving the page; a refusal stays at the field', (tester) async {
    final app = await _pump(tester);
    final before = _path(app);
    await _find(tester, 'approve');
    await _tap(tester, 'search-result-setting:$_approve');
    // the bounds are said, and a value outside them is refused where it was typed
    expect(find.textContaining('Between 0 and 100000'), findsOneWidget);
    await tester.enterText(_k('setting-value'), '999999');
    await _tap(tester, 'setting-save');
    expect(app.settings.writes, isEmpty);
    expect(_k('setting-value'), findsOneWidget);
    await tester.enterText(_k('setting-value'), '250');
    await _tap(tester, 'setting-save');
    expect(app.settings.writes.single.value, 250);
    expect(_k('setting-value'), findsNothing);
    expect(find.textContaining('Saved: '), findsOneWidget);
    expect(find.textContaining('250 currency units'), findsOneWidget);
    expect(_path(app), before);
    // found again, also among the recent ones, it says the new value
    await _find(tester, '');
    expect(_said(tester, 'setting:$_approve').last, startsWith('250 currency units · '));
  });

  testWidgets('a setting that names a place says the place, also among the recent ones', (tester) async {
    await _pump(tester, stock: _Stock(), stored: {settingKeyInvoiceSalePlace: _shop.id});
    await _find(tester, 'leave from');
    expect(_said(tester, _leaving).last, startsWith('SHOP · '));
    await _tap(tester, 'search-result-$_leaving');
    await _tap(tester, 'form-sheet-cancel');
    await _find(tester, '');
    expect(_said(tester, _leaving).last, startsWith('SHOP · '));
  });

  testWidgets('a setting is found also when the place it names cannot be read', (tester) async {
    await _pump(tester, stock: _Stock(answers: false), stored: {settingKeyInvoiceSalePlace: _shop.id});
    await _find(tester, 'leave from');
    expect(_said(tester, _leaving).last, isNot(contains(_shop.id)));
  });

  testWidgets('"Use the standard value" fills the field; only Save writes', (tester) async {
    final app = await _pump(tester);
    await _find(tester, 'approve');
    await _tap(tester, 'search-result-setting:$_approve');
    await tester.enterText(_k('setting-value'), '250');
    await _tap(tester, 'setting-standard');
    expect(app.settings.writes, isEmpty);
    await _tap(tester, 'setting-save');
    expect(app.settings.writes.single.value, 0);
  });

  // the sheet of showSettingSwitchedOff, reached as a person reaches it
  testWidgets('while single values are switched off the task switches them on and goes on to the value', (tester) async {
    final app = await _pump(tester, on: const {});
    await _find(tester, 'approve');
    await _tap(tester, 'search-result-setting:$_approve');
    expect(find.text('Changing single values is switched off'), findsOneWidget);
    expect(_k('setting-value'), findsNothing);
    await _tap(tester, 'setting-switch-on');
    // the function is one that asks before it is tried
    if (_k('feature-opt-in-confirm').evaluate().isNotEmpty) {
      await _tap(tester, 'feature-opt-in-confirm');
    }
    expect(app.c.read(enabledFeaturesSyncProvider), contains(WorkspaceFeature.configurableSettings));
    await tester.enterText(_k('setting-value'), '90');
    await _tap(tester, 'setting-save');
    expect(app.settings.writes.single.value, 90);
  });

  testWidgets('who may change the value but not switch functions is told who can', (tester) async {
    await _pump(tester, on: const {}, rights: const {WorkspacePermission.manageBilling});
    await _find(tester, 'approve');
    await _tap(tester, 'search-result-setting:$_approve');
    expect(_k('setting-switch-on'), findsNothing);
    expect(_k('setting-switched-off-who'), findsOneWidget);
  });

  testWidgets('a German screen finds it by German words', (tester) async {
    await _pump(tester, locale: const Locale('de'));
    await _find(tester, 'genehmigen');
    expect(_k('search-result-setting:$_approve'), findsOneWidget);
    await tester.enterText(_k('search-field'), 'approve');
    await tester.pump(searchDebounce);
    await tester.pumpAndSettle();
    expect(_k('search-result-setting:$_approve'), findsNothing);
  });

  testWidgets('"credit notes" says off in a new business; switched on from there it is on, with its parents', (tester) async {
    final app = await _pump(tester, on: const {});
    final before = _path(app);
    await _find(tester, 'credit notes');
    const id = 'function:invoiceCreditNotes';
    expect(_said(tester, id), ['Credit notes for invoices', 'off']);
    await _tap(tester, 'search-result-$id');
    expect(_k('feature-invoiceCreditNotes'), findsOneWidget);
    await _tap(tester, 'feature-invoiceCreditNotes');
    await _tap(tester, 'feature-switch-on-confirm');
    if (_k('feature-opt-in-confirm').evaluate().isNotEmpty) {
      await _tap(tester, 'feature-opt-in-confirm');
    }
    expect(
      app.c.read(enabledFeaturesSyncProvider),
      containsAll([WorkspaceFeature.invoicing, WorkspaceFeature.invoiceCreditNotes]),
    );
    expect(_path(app), before);
    await _tap(tester, 'sheet-close');
    await _find(tester, '');
    expect(_said(tester, id).last, 'on');
  });

  for (final (language, word) in [
    ('en', 'unpaid'),
    ('fr', 'impayé'),
    ('de', 'überfällig'),
    ('it', 'scaduto'),
    ('es', 'vencido'),
  ]) {
    testWidgets('"$word" finds the days before a reminder and the reminders themselves on a screen in $language', (tester) async {
      await _pump(tester, locale: Locale(language));
      await _find(tester, word);
      expect(_k('search-result-setting:$_reminder'), findsOneWidget);
      expect(_k('search-result-function:paymentReminders'), findsOneWidget);
      // the word leads there and is not shown
      expect(_said(tester, 'setting:$_reminder').join(' ').toLowerCase(), isNot(contains(word)));
      expect(_said(tester, 'function:paymentReminders').join(' ').toLowerCase(), isNot(contains(word)));
    });
  }

  // money asked before the goods or the work, which a quote does: the shop floor says it in many ways
  for (final (language, words) in [
    ('en', ['deposit', 'down payment', 'prepayment']),
    ('fr', ['acompte', 'arrhes', 'avance']),
    ('de', ['anzahlung', 'vorauszahlung']),
    ('it', ['acconto', 'caparra', 'anticipo']),
    ('es', ['anticipo', 'señal', 'pago a cuenta']),
  ]) {
    testWidgets('the words for a deposit find the quotes on a screen in $language', (tester) async {
      await _pump(tester, locale: Locale(language));
      await _find(tester, words.first);
      for (final word in words) {
        await tester.enterText(_k('search-field'), word);
        await tester.pump(searchDebounce);
        await tester.pumpAndSettle();
        expect(_k('search-result-function:customerQuotes'), findsOneWidget, reason: '"$word" leads nowhere');
      }
    });
  }

  // what a person types who looks at a movement of the bank that is no invoice: a charge, interest, the fee of a card
  // payout, and one nobody can explain yet
  for (final (language, words) in [
    ('en', ['bank fee', 'bank charge', 'interest', 'card fee', 'to clarify']),
    ('fr', ['frais bancaires', 'agios', 'intérêts', 'frais de carte', 'à éclaircir']),
    ('de', ['bankgebühr', 'bankspesen', 'zinsen', 'kartengebühr', 'zu klären']),
    ('it', ['commissione bancaria', 'spese bancarie', 'interessi', 'commissioni pos', 'da chiarire']),
    ('es', ['comisión bancaria', 'gastos bancarios', 'intereses', 'datáfono', 'por aclarar']),
  ]) {
    testWidgets('the words for a movement that is no invoice find the bank statements on a screen in $language', (tester) async {
      await _pump(tester, locale: Locale(language));
      await _find(tester, words.first);
      for (final word in words) {
        await tester.enterText(_k('search-field'), word);
        await tester.pump(searchDebounce);
        await tester.pumpAndSettle();
        expect(_k('search-result-function:bankImport'), findsOneWidget, reason: '"$word" leads nowhere');
      }
    });
  }

  // what a person types who looks for where an item is said to be sold, bought or free of charge
  for (final (language, words) in [
    ('en', ['not for sale', 'only bought', 'I sell this', 'I buy this', 'free of charge', 'free', 'gift']),
    ('fr', ['pas à vendre', 'acheté seulement', 'je vends', "j'achète", 'gratuit', 'cadeau']),
    ('de', ['nicht zu verkaufen', 'nur einkaufen', 'ich verkaufe das', 'ich kaufe das ein', 'kostenlos', 'geschenk']),
    ('it', ['non in vendita', 'solo acquistato', 'vendo questo', 'acquisto questo', 'gratuito', 'omaggio']),
    ('es', ['no está en venta', 'solo se compra', 'vendo este', 'compro este', 'gratis', 'regalo']),
  ]) {
    testWidgets('the words for what is sold, bought or free find the items on a screen in $language', (tester) async {
      await _pump(tester, on: {WorkspaceFeature.stockManagement}, locale: Locale(language));
      await _find(tester, words.first);
      for (final word in words) {
        await tester.enterText(_k('search-field'), word);
        await tester.pump(searchDebounce);
        await tester.pumpAndSettle();
        expect(_k('search-result-page:items'), findsOneWidget, reason: '"$word" leads nowhere');
      }
    });
  }

  testWidgets('"cash up" finds the count of the drawer, "refund" the credit notes', (tester) async {
    await _pump(tester);
    await _find(tester, 'cash up');
    expect(_k('search-result-setting:$_drawer'), findsOneWidget);
    await tester.enterText(_k('search-field'), 'refund');
    await tester.pump(searchDebounce);
    await tester.pumpAndSettle();
    expect(_said(tester, 'function:invoiceCreditNotes').first, 'Credit notes for invoices');
  });

  testWidgets('no function is found without the right to configure', (tester) async {
    await _pump(tester, rights: {...WorkspacePermission.values}..remove(WorkspacePermission.manageConfiguration));
    await _find(tester, 'credit notes');
    expect(_k('search-result-function:invoiceCreditNotes'), findsNothing);
  });

  testWidgets('a function the platform keeps for itself is not found', (tester) async {
    await _pump(tester);
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold).first))!;
    final kept = internalCapabilities.keys.first;
    await _find(tester, featureName(l10n, kept));
    expect(_k('search-result-function:${kept.name}'), findsNothing);
  });

  testWidgets('guest visits, not offered yet, are found only by a business that stores them on', (tester) async {
    const guests = WorkspaceFeature.guestParticipation;
    for (final on in [true, false]) {
      await _pump(tester, on: {if (on) guests});
      await _find(tester, featureName(AppLocalizationsEn(), guests));
      expect(_k('search-result-function:${guests.name}'), on ? findsOneWidget : findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
