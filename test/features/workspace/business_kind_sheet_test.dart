// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3549/#3550 — the kind chooser: the proposal is shown per kind, Cancel
// writes nothing, Save writes the kind and the confirmed features through
// the feature-write path with every box ticked, less what the owner unticks.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/demo/data/settings_repository.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/plan/providers/floor_plan_providers.dart';
import 'package:deskilo/features/workspace/domain/business_kind.dart';
import 'package:deskilo/features/workspace/domain/business_profile.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/widgets/business_kind_sheet.dart';
import 'package:deskilo/features/workspace/providers/business_kind_providers.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// Records the kind written instead of storing it.
class _Kinds implements BusinessKindRepository {
  final writes = <(String, List<String>)>[];

  /// #4168 — set to move the freelancer's profile after the owner opened the sheet.
  int freelancerVersion = 1;

  /// The profile of the shop.
  Map<String, bool> shop = _shop;

  /// #3730 — kinds a newer server offers beside the known ones.
  final extra = <BusinessKind>[];

  @override
  Future<List<BusinessKind>> kinds() async => [
    const BusinessKind(code: 'coworking', sortOrder: 10),
    const BusinessKind(code: 'studio', sortOrder: 20, profile: _noPlaces),
    const BusinessKind(code: 'practice', sortOrder: 30, profile: _noPlaces),
    const BusinessKind(code: 'salon', sortOrder: 40, profile: _noPlaces),
    BusinessKind(
      code: 'freelancer',
      sortOrder: 45,
      profile: _freelancer,
      profileVersion: freelancerVersion,
      profileDigest: 'v$freelancerVersion',
    ),
    BusinessKind(code: 'shop', sortOrder: 47, profile: shop),
    const BusinessKind(code: 'service', sortOrder: 50, profile: _noPlaces),
    ...extra,
  ];

  @override
  Future<void> setKind(
    String workspaceId, {
    required String kind,
    required List<String> moreKinds,
  }) async => writes.add((kind, moreKinds));

  @override
  Future<BusinessKindApplied> applyKind(
    String workspaceId, {
    required String requestId,
    required ReviewedKind reviewed,
    required Map<String, bool> flags,
    required Map<String, bool> expected,
    String? shopType,
  }) => throw const BusinessKindApplyUnsupported();
}

/// The profile 0834 seeds for the freelancer: no provider, no messages.
const _freelancer = {
  'standaloneInvoicing': true,
  'placeBooking': false,
  'moneyTab': true,
  'services': true,
  'invoicing': true,
  'billingCustomers': true,
  'customerQuotes': true,
  'purchases': true,
};

/// The profile 0890 seeds for the shop: the stock, the catalogue and the purchases, no places.
const _shop = {
  'placeBooking': false,
  'moneyTab': true,
  'services': true,
  'invoicing': true,
  'purchases': true,
  'purchaseOrders': true,
  'stockManagement': true,
  'stockReceiving': true,
  'stockTakeOut': true,
  'stockLots': true,
  'stockReorder': true,
  'stockItemGroups': true,
  'stockScanning': true,
};

/// The profile 0709 seeds for the kinds without places.
const _noPlaces = {
  'placeBooking': false,
  'moneyTab': true,
  'services': true,
  'invoicing': true,
  'onlinePayments': true,
  'messagesHub': true,
  'publicListings': true,
};

Future<(_Kinds, FakeWorkspaceRepository)> _open(
  WidgetTester tester, {
  Map<String, dynamic> flags = const {},
  FakeSettingsRepository? settings,
  List<BusinessKind> extra = const [],
  int floors = 0,
  Size size = const Size(900, 3000),
  String? country,
  Map<String, bool>? shop,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final kinds = _Kinds()
    ..extra.addAll(extra)
    ..shop = shop ?? _shop;
  final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: flags, countryCode: country ?? 'DE');
  await pumpApp(
    tester,
    const Scaffold(body: BusinessKindTile()),
    overrides: [
      ...standardTestOverrides(workspace: workspace),
      businessKindRepositoryProvider.overrideWithValue(kinds),
      // #4619 — the business's floors: places in use
      levelsProvider.overrideWith((ref) async => [
        for (var i = 0; i < floors; i++) Level(id: 'level-$i', workspaceId: 'ws-1', name: 'Floor $i', sortOrder: i),
      ]),
      settingsRepositoryProvider.overrideWithValue(settings ?? FakeSettingsRepository(const [])),
      businessProfileProvider.overrideWith(
        (ref) async => const BusinessProfile(kind: 'coworking'),
      ),
      myPermissionsProvider.overrideWithValue(const {
        WorkspacePermission.manageConfiguration,
      }),
    ],
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('business-kind-tile')));
  await tester.pumpAndSettle();
  return (kinds, workspace);
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the current kind proposes nothing; another kind says what '
      'switches on and off', (tester) async {
    await _open(tester);
    expect(
      find.byKey(const ValueKey('business-kind-no-change')),
      findsOneWidget,
    );
    await _tap(tester, 'business-kind-practice');
    expect(find.byKey(const ValueKey('business-kind-no-change')), findsNothing);
    expect(find.byKey(const ValueKey('business-kind-off')), findsOneWidget);
    expect(find.byKey(const ValueKey('business-kind-off-placeBooking')), findsOneWidget);
    expect(find.textContaining('not part of this version'), findsNothing);
    expect(find.text('These functions are in beta: tell us when something is wrong.'), findsOneWidget);
  });

  testWidgets('a shop saved without touching a box has its stock', (tester) async {
    final (kinds, workspace) = await _open(tester);
    await _tap(tester, 'business-kind-shop');
    await _tap(tester, 'business-kind-save');
    expect(kinds.writes.single.$1, 'shop');
    expect(workspace.flagWrites.last['stockManagement'], isTrue);
  });

  testWidgets('Cancel writes nothing', (tester) async {
    final (kinds, workspace) = await _open(tester);
    final before = workspace.flagWrites.length;
    await _tap(tester, 'business-kind-salon');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(kinds.writes, isEmpty);
    expect(workspace.flagWrites.length, before);
  });

  testWidgets('one yes writes the kind, switches the places off and '
      'what the kind needs on', (tester) async {
    final (kinds, workspace) = await _open(
      tester,
      flags: const {'invoicing': false, 'onlinePayments': false},
    );
    await _tap(tester, 'business-kind-practice');
    await _tap(tester, 'business-kind-more-studio');
    await _tap(tester, 'business-kind-save');

    expect(kinds.writes.single.$1, 'practice');
    expect(kinds.writes.single.$2, ['studio']);
    expect(find.byKey(const ValueKey('form-sheet-error')), findsNothing);
    final written = workspace.flagWrites.last;
    expect(written['placeBooking'], isFalse);
    expect((written['invoicing'], written['onlinePayments']), (true, true));
  });

  testWidgets('an unticked function stays off, and names what falls with it', (tester) async {
    final (_, workspace) = await _open(tester);
    await _tap(tester, 'business-kind-shop');
    await _tap(tester, 'business-kind-on-stockManagement');
    expect(tester.widget<CheckboxListTile>(find.byKey(const ValueKey('business-kind-on-stockLots'))).value, isFalse);
    expect(find.textContaining('Not switched on without Stock'), findsOneWidget);
    await _tap(tester, 'business-kind-save');
    expect(workspace.flagWrites.last.keys.where((k) => k.startsWith('stock')), isEmpty);
    expect(workspace.flagWrites.last['placeBooking'], isFalse, reason: 'the rest is as proposed');
  });

  testWidgets('ticking a function ticks what it needs', (tester) async {
    final (_, workspace) = await _open(tester);
    await _tap(tester, 'business-kind-shop');
    await _tap(tester, 'business-kind-on-stockManagement');
    await _tap(tester, 'business-kind-on-stockLots');
    expect(find.textContaining('Ticked as well'), findsOneWidget);
    await _tap(tester, 'business-kind-save');
    expect((workspace.flagWrites.last['stockManagement'], workspace.flagWrites.last['stockLots']), (true, true));
    expect(workspace.flagWrites.last.containsKey('stockReorder'), isFalse);
  });

  testWidgets('a shop that becomes a studio is told what stays on', (tester) async {
    await _open(tester, flags: const {'placeBooking': false, 'stockManagement': true, 'supplyExpenses': true});
    await _tap(tester, 'business-kind-studio');
    final stays = find.byKey(const ValueKey('business-kind-stays-on'));
    expect(find.descendant(of: stays, matching: find.textContaining('Stock')), findsOneWidget);
    expect(find.descendant(of: stays, matching: find.byType(Checkbox)), findsNothing, reason: 'names only');
  });

  testWidgets('a country without a till is told so, and the till is not written', (tester) async {
    final (_, workspace) = await _open(tester, country: 'PT', shop: const {..._shop, 'counterReceipts': true});
    await _tap(tester, 'business-kind-shop');
    expect(find.text('There is no till for Portugal yet.'), findsOneWidget);
    await _tap(tester, 'business-kind-save');
    expect(workspace.flagWrites.last.containsKey('counterReceipts'), isFalse);
  });

  testWidgets('Italy is told that its invoices wait, and what works, by the functions of the kind', (tester) async {
    await _open(tester, country: 'IT');
    await _tap(tester, 'business-kind-shop');
    final note = find.byKey(const ValueKey('business-kind-no-channel'));
    expect(tester.widget<Text>(note).data, contains('Invoices wait until this app can use the national channel of Italy.'));
    expect(tester.widget<Text>(note).data, contains('Stock'));
    await _tap(tester, 'business-kind-studio');
    expect(tester.widget<Text>(note).data, isNot(contains('Stock')), reason: 'a studio gets no stock');
    expect(tester.widget<Text>(note).data, contains(' work'));
  });

  testWidgets('a screen reader hears which kind is chosen, in a group with a name', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester);
    await _tap(tester, 'business-kind-salon');
    expect(find.bySemanticsLabel('What kind of business is it?'), findsWidgets);
    Matcher radio({required bool chosen}) =>
        isSemantics(isInMutuallyExclusiveGroup: true, hasCheckedState: true, isChecked: chosen);
    expect(tester.getSemantics(find.byKey(const ValueKey('business-kind-salon'))), radio(chosen: true));
    expect(tester.getSemantics(find.byKey(const ValueKey('business-kind-shop'))), radio(chosen: false));
    semantics.dispose();
  });

  for (final (width, columns) in [(390.0, false), (768.0, true), (1440.0, true)]) {
    testWidgets('at ${width.toInt()} px the button stays in view, ${columns ? 'the lists in two columns' : 'the task a page'}',
        (tester) async {
      await _open(tester, size: Size(width, 900), flags: const {'multiSite': false});
      await _tap(tester, 'business-kind-shop');
      expect(find.byKey(const ValueKey('business-kind-columns')), columns ? findsOneWidget : findsNothing);
      expect(find.byKey(ValueKey(columns ? 'task-side-panel' : 'task-page')), findsOneWidget);
      final button = tester.getRect(find.byKey(const ValueKey('business-kind-save')));
      expect(button.bottom, lessThanOrEqualTo(900));
      expect(button.top, greaterThan(800), reason: 'fixed at the bottom');
      expect(button.height, greaterThanOrEqualTo(48));
      if (!columns) expect(tester.getSize(find.byKey(const ValueKey('task-page'))), Size(width, 900));
    });

    testWidgets('at ${width.toInt()} px with text at 200 % nothing is cut', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final (kinds, _) = await _open(tester, size: Size(width, 900));
      await _tap(tester, 'business-kind-shop');
      expect(tester.takeException(), isNull);
      await _tap(tester, 'business-kind-save');
      expect(kinds.writes.single.$1, 'shop');
    });
  }

  for (final width in [390.0, 1440.0]) {
    testWidgets('at ${width.toInt()} px every control of the sheet is large enough for a finger', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _open(tester);
      await tester.tap(find.byKey(const ValueKey('business-kind-shop')));
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    });
  }

  testWidgets('Freelancer is offered between Salon and Service; it switches '
      'the places off and saves as its own kind', (tester) async {
    final (kinds, workspace) = await _open(tester);
    expect(find.byKey(const ValueKey('business-kind-freelancer')), findsOneWidget);
    await _tap(tester, 'business-kind-freelancer');
    expect(find.byKey(const ValueKey('business-kind-off')), findsOneWidget);
    await _tap(tester, 'business-kind-save');
    expect(kinds.writes.single.$1, 'freelancer');
    expect(workspace.flagWrites.last['placeBooking'], isFalse);
    expect(workspace.flagWrites.last.containsKey('onlinePayments'), isFalse);
  });

  testWidgets('Shop is offered between Freelancer and Service; it proposes the stock, asks the type and writes it', (tester) async {
    final registry = (jsonDecode(File('assets/instance/settings_registry.json').readAsStringSync()) as List)
        .map((row) => SettingDefinition.fromJson(row as Map<String, Object?>));
    final settings = FakeSettingsRepository(registry);
    final (kinds, workspace) = await _open(tester, settings: settings);
    expect(find.byKey(const ValueKey('business-kind-shop')), findsOneWidget);
    expect(find.byKey(const ValueKey('business-kind-shop-type')), findsNothing, reason: 'no type until the business is a shop');
    await _tap(tester, 'business-kind-shop');
    expect(find.byKey(const ValueKey('business-kind-shop-type')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('business-kind-shop-type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bakery').last);
    await tester.pumpAndSettle();
    await _tap(tester, 'business-kind-save');
    expect(kinds.writes.single.$1, 'shop');
    expect(workspace.flagWrites.last['stockManagement'], isTrue, reason: 'the shop proposes the stock');
    expect(workspace.flagWrites.last['placeBooking'], isFalse);
    expect((settings.writes.single.key, settings.writes.single.value), ('business.shop_type', 'bakery'));
  });

  testWidgets('a profile that changed after the owner opened the sheet is '
      'refused, nothing is written, and the owner is asked to review again',
      (tester) async {
    final (kinds, workspace) = await _open(tester);
    await _tap(tester, 'business-kind-freelancer');
    final before = workspace.flagWrites.length;
    kinds.freelancerVersion = 2;
    await _tap(tester, 'business-kind-save');
    expect(kinds.writes, isEmpty);
    expect(workspace.flagWrites.length, before);
    expect(find.byKey(const ValueKey('form-sheet-error')), findsOneWidget);
    expect(find.textContaining('updated while you were choosing'), findsOneWidget);
  });

  testWidgets('#4619 — with floors, a kind without places keeps place booking unless the owner unticks it, and says it '
      'hides, never deletes', (tester) async {
    final (_, workspace) = await _open(tester, floors: 3);
    await _tap(tester, 'business-kind-studio');
    expect(find.byKey(const ValueKey('business-kind-hides-never-deletes')), findsOneWidget);
    expect(tester.widget<CheckboxListTile>(find.byKey(const ValueKey('business-kind-keep-places'))).value, isTrue,
        reason: 'places in use are kept by default');
    await _tap(tester, 'business-kind-save');
    expect(workspace.flagWrites.any((w) => w.containsKey('placeBooking')), isFalse, reason: 'kept: place booking is not written off');
  });

  testWidgets('#4619 — unticked, place booking is switched off as the kind proposes', (tester) async {
    final (_, workspace) = await _open(tester, floors: 3);
    await _tap(tester, 'business-kind-studio');
    await _tap(tester, 'business-kind-keep-places');
    await _tap(tester, 'business-kind-save');
    expect(workspace.flagWrites.last['placeBooking'], isFalse);
  });

  testWidgets('#3730 — a kind whose profile names a feature this app does '
      'not know is explained and refused before anything is written', (
    tester,
  ) async {
    final (kinds, workspace) = await _open(
      tester,
      extra: const [
        BusinessKind(
          code: 'future_kind',
          sortOrder: 60,
          profile: {'futureFeature': true, 'invoicing': true},
        ),
      ],
    );
    final before = workspace.flagWrites.length;
    await _tap(tester, 'business-kind-future_kind');
    expect(
      find.byKey(const ValueKey('business-kind-unknown-features')),
      findsOneWidget,
    );
    await _tap(tester, 'business-kind-save');

    expect(tester.takeException(), isNull);
    expect(kinds.writes, isEmpty);
    expect(workspace.flagWrites.length, before);
    expect(find.byKey(const ValueKey('form-sheet-error')), findsOneWidget);
    expect(find.textContaining('Update the app'), findsWidgets);
  });
}
