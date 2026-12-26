// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 P2a -- the one catalogue of passes and memberships: a row of the server's catalogue reads as an entry with its
// kind, unit, uses, validity, price and the editor that owns it; the page lists what is offered by kind and what is no
// longer offered, each entry opening its editor, at a phone and at a desk window; a member's page reads back what they
// hold; and the Demo's catalogue is made from its own carnets, packages, shares and studio products.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/money/domain/service_category.dart';
import 'package:deskilo/features/money/presentation/widgets/held_uses_tile.dart';
import 'package:deskilo/features/money/providers/service_category_providers.dart';
import 'package:deskilo/features/money/providers/use_catalogue_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

Map<String, Object?> _row(
  String id,
  String kind,
  String unit, {
  Object? sessions,
  String validity = 'none',
  bool active = true,
  String? legacy,
  int? share,
  String fee = 'price',
  int? months,
  List<String>? categories,
}) => {
  'id': id,
  'kind': kind,
  'unit': unit,
  'name': id,
  'price_minor': 5000,
  'currency': 'EUR',
  'active': active,
  'legacy': legacy == null ? null : {'table': legacy, 'id': id},
  'sessions': sessions,
  'validity_rule': validity,
  'validity_days': null,
  'validity_months': months,
  'share_pct': share,
  'quota': null,
  'quota_period': share == null ? null : 'month',
  'fee_rule': fee,
  'category_ids': ?categories,
};

final _entries = [
  CatalogueEntry.fromRow(
    _row(
      'Half time',
      'membership',
      'half_day',
      legacy: 'subscription_levels',
      share: 50,
      fee: 'share_band',
    ),
  )!,
  CatalogueEntry.fromRow(
    _row(
      'Carnet 10',
      'session_pass',
      'half_day',
      sessions: 10,
      validity: 'months',
      months: 6,
      legacy: 'credit_products',
    ),
  )!,
  CatalogueEntry.fromRow(
    _row('Ten classes', 'session_pass', 'session', sessions: 10),
  )!,
  CatalogueEntry.fromRow(
    _row(
      'Day guest',
      'single_session',
      'day',
      sessions: 1,
      legacy: 'guest_pass_offers',
    ),
  )!,
  CatalogueEntry.fromRow(
    _row(
      'Old pack',
      'session_pass',
      'half_day',
      sessions: 10,
      validity: 'calendar_month',
      legacy: 'packages',
      active: false,
    ),
  )!,
  CatalogueEntry.fromRow(
    _row(
      'package',
      'session_pass',
      'half_day',
      sessions: 1000,
      validity: 'calendar_month',
      legacy: 'quota_extensions',
      active: false,
    ),
  )!,
];

/// A pass of ten the studio sells, limited to [categories].
CatalogueEntry _studioPass(String name, List<String> categories, {bool active = true}) => CatalogueEntry.fromRow(
  _row(name, 'session_pass', 'session', sessions: 10, categories: categories, active: active),
)!;

/// What a studio with yoga and languages sells beside a carnet, by name as the server lists it.
final _studioEntries = [
  _studioPass('Both ten', ['c-yoga', 'c-lang']),
  _entries[1],
  _studioPass('Every ten', []),
  _studioPass('French ten', ['c-lang']),
  CatalogueEntry.fromRow(_row('Lesson pass', 'membership', 'session', categories: ['c-lang']))!,
  _studioPass('Morning ten', ['c-yoga']),
  _studioPass('Older French', ['c-lang'], active: false),
  _entries[4],
  _studioPass('Older yoga', ['c-yoga'], active: false),
];

/// The studio's categories, yoga before languages: activities, or categories that are none.
List<ServiceCategory> _categories({required bool activities}) => [
  for (final (id, label, variant) in const [('c-yoga', 'Yoga', 'studio'), ('c-lang', 'Languages', 'languages')])
    ServiceCategory(
      id: id,
      code: id,
      label: label,
      sortOrder: 0,
      retired: false,
      activity: ServiceActivity(variant: activities ? variant : null),
    ),
];

/// The texts of [section] that are one of [texts], from its top to its end.
List<String> _inOrder(WidgetTester tester, String section, Set<String> texts) {
  final found = find.descendant(
    of: find.byKey(ValueKey('use-catalogue-section-$section')),
    matching: find.byWidgetPredicate((w) => w is Text && texts.contains(w.data)),
  );
  final lines = [
    for (final e in found.evaluate())
      ((e.widget as Text).data!, tester.getTopLeft(find.byElementPredicate((other) => other == e)).dy),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  return [for (final (text, _) in lines) text];
}

/// The headings of the activities.
const _headings = {'Yoga', 'Languages', 'Several activities', 'All activities'};

/// The page at [route], [size] large, with [entries] and the categories as [categories] reads them.
Future<void> _open(
  WidgetTester tester,
  Size size, {
  List<CatalogueEntry>? entries,
  Future<List<ServiceCategory>> Function()? categories,
  String route = '/money/catalogue',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = InMemoryUseCatalogue();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(useCatalogue: repo),
        enabledFeaturesSyncProvider.overrideWithValue(
          WorkspaceFeature.values.toSet(),
        ),
        useCatalogueProvider.overrideWith((ref, ws) async => entries ?? _entries),
        if (categories != null) serviceCategoriesProvider.overrideWith((ref, _) => categories()),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .push(route),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('an entry read from the server', () {
    test('says its kind, unit, uses, validity, price rule and owner', () {
      final share = _entries[0];
      expect(
        (
          share.kind,
          share.unit,
          share.sharePct,
          share.priceByBand,
          share.owner,
        ),
        (
          UseKind.membership,
          PriceUnit.halfDay,
          50,
          true,
          CatalogueOwner.shareLevels,
        ),
      );
      final carnet = _entries[1];
      expect(
        (
          carnet.kind,
          carnet.uses,
          carnet.validity,
          carnet.validityMonths,
          carnet.owner,
        ),
        (UseKind.pass, 10, Validity.months, 6, CatalogueOwner.carnets),
      );
      expect(
        (_entries[2].unit, _entries[2].owner),
        (PriceUnit.session, CatalogueOwner.studio),
        reason: 'a studio product names no coworking row',
      );
      expect(_entries[3].kind, UseKind.singleUse);
    });

    test('an unknown unit or kind is not read as something else', () {
      expect(
        CatalogueEntry.fromRow(_row('x', 'membership', 'fortnight')),
        isNull,
      );
      expect(CatalogueEntry.fromRow(_row('x', 'voucher', 'day')), isNull);
    });

    test('says the categories it is limited to: some, none, or that it is not known; a till item changes nothing of it', () {
      final [both, everything, unknown] = [
        _studioPass('Both ten', ['c-yoga', 'c-lang']),
        _studioPass('Every ten', []),
        _entries[2],
      ];
      expect(
        [both.categoryIds, everything.categoryIds, unknown.categoryIds],
        [{'c-yoga', 'c-lang'}, isEmpty, isNull],
      );
      expect(both.withTillItem('item').categoryIds, both.categoryIds);
      expect(both.withTillItem('item').catalogueItemId, 'item');
    });

    test('the sections: offered by kind, then the rest; a month extension is a holding, never an entry', () {
      final s = catalogueSections(_entries);
      expect([for (final k in UseKind.values) s.offered[k]!.length], [1, 2, 1]);
      expect(s.retired.map((e) => e.name), ['Old pack']);
    });

    test(
      'what a person holds reads per unit, with the memberships in force',
      () {
        final held = HeldUses.fromJson({
          'left': {'half_day': 6, 'session': 7, 'fortnight': 3},
          'memberships': [
            {'name': '50 %', 'share_pct': 50},
          ],
        });
        expect(held.left, {PriceUnit.halfDay: 6, PriceUnit.session: 7});
        expect(held.memberships.single.sharePct, 50);
        expect(const HeldUses(left: {}, memberships: []).isEmpty, isTrue);
      },
    );
  });

  for (final (name, size) in [
    ('a phone', const Size(390, 844)),
    ('a desk window', const Size(1440, 900)),
  ]) {
    testWidgets(
      'on $name the page lists what is offered by kind and what is not, each with its terms',
      (tester) async {
        await _open(tester, size);
        for (final key in ['membership', 'pass', 'singleUse', 'retired']) {
          expect(
            find.byKey(ValueKey('use-catalogue-section-$key')),
            findsOneWidget,
            reason: key,
          );
        }
        expect(find.textContaining("of the month's open half days"), findsOneWidget);
        expect(find.textContaining('by its fee band'), findsOneWidget);
        expect(find.textContaining('10 half-days'), findsWidgets);
        expect(find.textContaining('valid 6 months'), findsOneWidget);
        expect(
          find.text('package'),
          findsNothing,
          reason: 'a month extension is not sold',
        );
      },
    );
  }

  for (final width in const [390.0, 1440.0]) {
    final size = Size(width, 900);
    final names = {for (final e in _studioEntries) e.name, ..._headings};

    testWidgets('at ${width.round()} the passes of the studio stand under their activity, the coworking\'s before them', (tester) async {
      await _open(tester, size, entries: _studioEntries, categories: () async => _categories(activities: true));
      expect(_inOrder(tester, 'pass', names), [
        'Carnet 10',
        'Yoga', 'Morning ten',
        'Languages', 'French ten',
        'Several activities', 'Both ten',
        'All activities', 'Every ten',
      ]);
      expect(_inOrder(tester, 'retired', names), ['Old pack', 'Yoga', 'Older yoga', 'Languages', 'Older French']);
      expect(_inOrder(tester, 'membership', names), ['Lesson pass'], reason: 'one group alone needs no heading');
      expect(tester.getSemantics(find.text('Several activities')).flagsCollection.isHeader, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('at ${width.round()} the products page of the studio groups them the same way', (tester) async {
      await _open(tester, size,
          entries: _studioEntries, categories: () async => _categories(activities: true), route: '/sessions/products');
      expect(_inOrder(tester, 'pass', names), [
        'Yoga', 'Morning ten',
        'Languages', 'French ten',
        'Several activities', 'Both ten',
        'All activities', 'Every ten',
      ]);
      expect(tester.takeException(), isNull);
    });

    for (final (without, read) in [
      ('without activities', () async => _categories(activities: false)),
      ('with categories that cannot be read', () async => throw StateError('not read')),
      ('while the categories load', () => Completer<List<ServiceCategory>>().future),
    ]) {
      testWidgets('at ${width.round()}, $without, the page stands as it was', (tester) async {
        await _open(tester, size, entries: _studioEntries, categories: read);
        expect(_inOrder(tester, 'pass', names), ['Both ten', 'Carnet 10', 'Every ten', 'French ten', 'Morning ten']);
        expect(_inOrder(tester, 'retired', names), ['Older French', 'Old pack', 'Older yoga']);
        expect(find.text('Retry'), findsNothing, reason: 'headings are nothing to say an error about');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('an entry opens the page that edits it', (tester) async {
    await _open(tester, const Size(1440, 900));
    final carnet = find.byKey(const ValueKey('use-catalogue-open-Carnet 10'));
    await Scrollable.ensureVisible(tester.element(carnet));
    await tester.tap(carnet);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('use-catalogue-open-Carnet 10')),
      findsNothing,
      reason: 'the billing page is open',
    );
  });

  testWidgets("a member's page reads back what they hold", (tester) async {
    final repo = InMemoryUseCatalogue(
      held: {
        'm-1': const HeldUses(
          left: {PriceUnit.halfDay: 6},
          memberships: [(name: '50 %', sharePct: 50)],
        ),
      },
    );
    await pumpApp(
      tester,
      const Material(
        child: HeldUsesTile(workspaceId: 'ws', memberId: 'm-1'),
      ),
      overrides: [...standardTestOverrides(useCatalogue: repo)],
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('6 half-days left'), findsOneWidget);
    expect(find.textContaining('Membership 50'), findsOneWidget);
  });

  test("the Demo's catalogue is made from its own carnets, packages, shares and studio products", () async {
    final fixture = DemoFixture.build();
    final container = ProviderContainer(overrides: demoOverrides(fixture))
      ..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    final all = await container.read(
      useCatalogueProvider(demoFirstSpaceId).future,
    );
    final byOwner = {
      for (final o in CatalogueOwner.values)
        o: [
          for (final e in all)
            if (e.owner == o) e.name,
        ],
    };
    expect(
      byOwner[CatalogueOwner.carnets],
      isNotEmpty,
      reason: 'the carnets the Demo sells',
    );
    expect(
      byOwner[CatalogueOwner.dayPackages],
      isNotEmpty,
      reason: 'its day package',
    );
    expect(
      byOwner[CatalogueOwner.shareLevels],
      isNotEmpty,
      reason: 'the shares it offers',
    );
    expect(
      byOwner[CatalogueOwner.studio],
      isNotEmpty,
      reason: "the studio's passes and memberships",
    );
    final credits = fixture.credits;
    for (final c in credits.products) {
      expect(
        all
            .where((e) => e.owner == CatalogueOwner.carnets && e.name == c.name)
            .single
            .uses,
        c.halfDays,
      );
    }
  });
}
