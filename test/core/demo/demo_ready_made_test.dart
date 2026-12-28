// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A ready-made configuration applied in the Demo: what it holds stands in the Demo's own services, activities, passes,
// class rooms, groups and units, once, in the language of the app; what has no place there is named.
import 'package:deskilo/core/demo/data/workspace_repository.dart' show FakeWorkspaceRepository;
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/providers/money_queries_providers.dart';
import 'package:deskilo/features/money/providers/service_category_providers.dart';
import 'package:deskilo/features/profile/providers/personal_appearance_providers.dart';
import 'package:deskilo/features/sessions/providers/session_product_providers.dart';
import 'package:deskilo/features/sessions/providers/session_resource_providers.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/stock/providers/workspace_units_providers.dart';
import 'package:deskilo/features/workspace/domain/configuration_refusal.dart';
import 'package:deskilo/features/workspace/domain/workspace_template.dart';
import 'package:deskilo/features/workspace/providers/local_setup_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late ProviderContainer demo;
  late String language;

  setUp(() async {
    language = 'de';
    demo = ProviderContainer(
      overrides: [...demoOverrides(DemoFixture.build()), shownLanguageCodeProvider.overrideWith((ref) => language)],
    )..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(demo.dispose);
    await demo.read(currentWorkspaceProvider.future);
  });

  Future<TemplateApplyResult> apply(String kind) =>
      demo.read(workspaceRepositoryProvider).applyWorkspaceTemplate(demoFirstSpaceId, 'tpl-ready_$kind');

  Future<List<ServiceItem>> services() =>
      demo.read(commercialTermsProvider).fetchServices(demoFirstSpaceId, includeInactive: true);

  /// Everything a configuration writes, by name.
  Future<List<String>> held() async => [
    for (final s in await services()) 's ${s.name} ${s.active} ${s.priceCents} ${s.categoryId}',
    for (final c in await demo.read(serviceCategoryRepositoryProvider).categories(demoFirstSpaceId)) 'a ${c.label}',
    for (final p in await demo.read(sessionProductRepositoryProvider).products(demoFirstSpaceId)) 'p ${p.name}',
    for (final r in await demo.read(sessionResourceRepositoryProvider).rooms(demoFirstSpaceId)) 'r ${r.name}',
    for (final g in await demo.read(itemGroupsProvider).groups(demoFirstSpaceId)) 'g ${g.name} ${g.items}',
    for (final u in await demo.read(workspaceUnitsProvider).units(demoFirstSpaceId)) 'u ${u.code} ${u.label}',
  ];

  test('a studio applied in the Demo has its three classes in German, once', () async {
    final before = {for (final s in await services()) s.id};
    final answer = await apply('studio');

    final made = [for (final s in await services()) if (!before.contains(s.id)) s];
    final classes = [for (final s in made) if (s.session.offeredAs == ServiceOffer.klass) s];
    expect(classes.map((s) => s.name), unorderedEquals(['Yogastunde', 'Sanftes Yoga', 'Pilatesstunde']));
    expect(made.where((s) => s.active), isEmpty, reason: 'nothing is offered before it has a price');
    expect(classes.singleWhere((s) => s.name == 'Yogastunde').session.usualCapacity, 12);
    final yoga = (await demo.read(serviceCategoryRepositoryProvider).categories(demoFirstSpaceId))
        .singleWhere((c) => c.id == classes.firstWhere((s) => s.name == 'Yogastunde').categoryId);
    final room = (await demo.read(sessionResourceRepositoryProvider).rooms(demoFirstSpaceId))
        .singleWhere((r) => r.name == 'Übungsraum');
    expect(yoga.label, 'Yoga');
    expect(yoga.activity.roomIds, {room.id});
    final card = (await demo.read(sessionProductRepositoryProvider).products(demoFirstSpaceId))
        .singleWhere((p) => p.name == 'Zehnerkarte');
    expect((card.active, card.sessions, card.categoryIds.contains(yoga.id)), (false, 10, true));

    List<String> left(ConfigurationRefusalCode code) => [
      for (final r in answer.refused)
        if (r.code == code)
          if (r.name.isEmpty) r.entity else r.name,
    ];
    expect(left(ConfigurationRefusalCode.unknownHere), ['business_kinds', 'booking_rules', 'closure_days', 'features'],
        reason: 'what the Demo has no place for');
    expect(left(ConfigurationRefusalCode.price), containsAll(['Yogastunde', 'Zehnerkarte']));
    expect((await demo.read(workspaceRepositoryProvider).leftOutOf(demoFirstSpaceId)).refused, answer.refused);

    final once = await held();
    await apply('studio');
    expect(await held(), once, reason: 'applied twice changes nothing');
    language = 'fr';
    demo.invalidate(shownLanguageCodeProvider);
    await apply('studio');
    expect(await held(), once, reason: 'nor does the language');
  });

  test('a shop brings its groups, its box of twelve and its articles', () async {
    final before = {for (final s in await services()) s.id};
    await apply('shop');
    final made = [for (final s in await services()) if (!before.contains(s.id)) s];
    expect(made, hasLength(5));
    expect(made.every((s) => s.stockable && !s.active), isTrue);
    final groups = {for (final g in await demo.read(itemGroupsProvider).groups(demoFirstSpaceId)) g.name: g.items};
    expect(groups.keys, containsAll(['Geschenke', 'Schreibwaren', 'Verpackung']));
    expect((groups['Geschenke'] ?? 0) + (groups['Schreibwaren'] ?? 0) + (groups['Verpackung'] ?? 0), 5);
    final box = (await demo.read(workspaceUnitsProvider).units(demoFirstSpaceId)).singleWhere((u) => u.code == 'box_12');
    expect(box.label, 'Karton mit 12 Stück');
    final stock = demo.read(stockConfigCommandsProvider);
    final boxed = [
      for (final s in made)
        for (final u in (await stock.item(demoFirstSpaceId, s.id))!.units) (u.unit, u.factorNum, u.defaultPurchase),
    ];
    expect(boxed, [('box_12', 12, true), ('box_12', 12, true)]);

    final once = await held();
    await apply('shop');
    expect(await held(), once);
  });

  test('a service of the business with that name keeps its price', () async {
    final terms = demo.read(commercialTermsProvider);
    final own = await terms.createService(demoFirstSpaceId, name: 'Haarschnitt', priceCents: 3500);
    final answer = await apply('salon');
    final cuts = [for (final s in await services()) if (s.name == 'Haarschnitt') s];
    expect(cuts.map((s) => (s.id, s.priceCents, s.active)), [(own.id, 3500, true)]);
    expect(answer.refused.map((r) => r.name), isNot(contains('Haarschnitt')));
  });

  test('a business that uses neither services nor purchases is told so, and gets the rest', () async {
    final business = await demo.read(currentWorkspaceProvider.future);
    final all = demo.read(workspaceListRepositoryProvider);
    expect(all, isA<FakeWorkspaceRepository>());
    final held = (all as FakeWorkspaceRepository).workspaces;
    final at = held.indexWhere((w) => w.id == business!.id);
    held[at] = held[at].copyWith(featureFlags: {...held[at].featureFlags, 'services': false, 'purchaseOrders': false});
    demo.invalidate(myWorkspacesProvider);
    await demo.read(currentWorkspaceProvider.future);
    final before = (await services()).length;
    final answer = await apply('studio');
    expect((await services()).length, before);
    expect(
      [for (final r in answer.refused) if (r.code == ConfigurationRefusalCode.feature) r.name],
      containsAll(['Yogastunde', 'Pilatesstunde']),
    );
    expect((await demo.read(sessionProductRepositoryProvider).products(demoFirstSpaceId)).map((p) => p.name), contains('Zehnerkarte'));
  });

  test('what is read before anything is applied is in the language of the app', () async {
    final inspected = await demo.read(workspaceRepositoryProvider).inspectWorkspaceTemplate('tpl-ready_studio');
    expect(inspected.name, 'Yoga- und Bewegungsstudio');
    expect(inspected.fields.map((f) => f.value), allOf(contains('Yogastunde'), isNot(contains('Yoga class'))));
    final needs = await demo.read(localSetupRepositoryProvider).templateNeeds('tpl-ready_studio');
    expect(needs.expand((n) => n.names), allOf(contains('Yogastunde'), isNot(contains('Yoga class'))));
  });
}
