// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- the passes and memberships, edited from Master data while the session passes are on: a pass is
// added with its sessions, days and price; a membership asks for its quota, not for days; a pass without sessions or price
// is refused under its fields and nothing is stored; a change made over someone else's is refused and the list read again;
// a product is archived and brought back. It fits a phone. #4796: a membership with a period and no quota is refused,
// never saved as unlimited.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/sessions/domain/session_products.dart';
import 'package:deskilo/features/sessions/providers/session_product_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

const _phone = Size(390, 844);

Future<InMemorySessionProducts> _pump(
  WidgetTester tester, {
  Size size = const Size(800, 1400),
  InMemorySessionProducts? products,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = products ?? InMemorySessionProducts();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionProducts: repo),
        // #4718 P3: with the one catalogue on, this page is the catalogue filtered to sessions
        // (use_catalogue_editor_test); here the studio's own list, so the catalogue is off.
        enabledFeaturesSyncProvider.overrideWithValue(
          {...WorkspaceFeature.values}..remove(WorkspaceFeature.useCatalogue),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .push('/sessions/products'),
  );
  await tester.pumpAndSettle();
  return repo;
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

const _ten = SessionProduct(
  id: 'p-ten',
  kind: SessionProductKind.sessionPass,
  name: 'Ten classes',
  sessions: 10,
  validityDays: 180,
  priceMinor: 12000,
  currency: 'EUR',
);

void main() {
  testWidgets(
    'a pass is added with its sessions, days and price, archived and brought back',
    (tester) async {
      final repo = await _pump(tester);
      expect(_key('session-products-none'), findsOneWidget);
      await tester.tap(_key('session-product-add'));
      await tester.pumpAndSettle();
      await tester.enterText(_key('session-product-name'), 'Ten classes');
      await tester.enterText(_key('session-product-productSessions'), '10');
      await tester.enterText(_key('session-product-productValidity'), '180');
      await tester.enterText(_key('session-product-price'), '120');
      await _tap(tester, _key('session-product-save'));
      final saved = (await repo.products('ws-1')).single;
      expect(
        (saved.kind, saved.sessions, saved.validityDays, saved.priceMinor),
        (SessionProductKind.sessionPass, 10, 180, 12000),
      );
      expect(
        find.textContaining('10 sessions, valid 180 days'),
        findsOneWidget,
      );

      await _tap(tester, _key('session-product-archive-${saved.id}'));
      expect((await repo.products('ws-1')).single.active, isFalse);
      await _tap(tester, _key('session-product-restore-${saved.id}'));
      expect((await repo.products('ws-1')).single.active, isTrue);
    },
  );

  testWidgets('a membership asks for its quota, not for days', (tester) async {
    final repo = await _pump(tester);
    await tester.tap(_key('session-product-add'));
    await tester.pumpAndSettle();
    await _tap(tester, _key('session-product-kind-membership'));
    expect(_key('session-product-productValidity'), findsNothing);
    await tester.enterText(_key('session-product-name'), 'Two a week');
    await _tap(tester, _key('session-product-quota-week'));
    await tester.enterText(_key('session-product-productQuota'), '2');
    await tester.enterText(_key('session-product-price'), '59');
    await tester.pumpAndSettle();
    expect(find.text('€59.00 a month'), findsOneWidget, reason: 'the price is read as it will be asked');
    await _tap(tester, _key('session-product-save'));
    final saved = (await repo.products('ws-1')).single;
    expect(
      (
        saved.kind,
        saved.sessions,
        saved.validityDays,
        saved.quotaPeriod,
        saved.quota,
      ),
      (SessionProductKind.membership, null, null, SessionQuotaPeriod.week, 2),
    );
  });

  testWidgets(
    '#4796: a membership per week whose quota is cleared is refused under the quota, and nothing is stored',
    (tester) async {
      final repo = await _pump(tester);
      await _tap(tester, _key('session-product-add'));
      await _tap(tester, _key('session-product-kind-membership'));
      await tester.enterText(_key('session-product-name'), 'Per week');
      await _tap(tester, _key('session-product-quota-week'));
      await tester.enterText(_key('session-product-productQuota'), '');
      await tester.enterText(_key('session-product-price'), '59');
      await _tap(tester, _key('session-product-save'));
      expect(
        find.text('A number from 1 to ${SessionProductLimits.maxQuota}.'),
        findsOneWidget,
      );
      expect(await repo.products('ws-1'), isEmpty, reason: 'never saved as unlimited');
    },
  );

  testWidgets(
    'a pass without sessions or price is refused under its fields, and nothing is stored',
    (tester) async {
      final repo = await _pump(tester);
      await tester.tap(_key('session-product-add'));
      await tester.pumpAndSettle();
      await tester.enterText(_key('session-product-name'), 'Empty');
      await tester.enterText(_key('session-product-productSessions'), '0');
      await _tap(tester, _key('session-product-save'));
      expect(
        find.text('A number from 1 to ${SessionProductLimits.maxSessions}.'),
        findsOneWidget,
      );
      expect(await repo.products('ws-1'), isEmpty);
    },
  );

  testWidgets(
    'a change made over someone else\'s is refused, and the list is read again',
    (tester) async {
      final repo = await _pump(
        tester,
        products: InMemorySessionProducts(
          products: {
            'ws-1': [_ten],
          },
        ),
      );
      await tester.tap(_key('session-product-open-p-ten'));
      await tester.pumpAndSettle();
      // someone else raises the price while the sheet is open
      await repo.saveProduct(
        'ws-1',
        _ten.draft,
        id: 'p-ten',
        expectedRevision: 1,
      );
      await tester.enterText(_key('session-product-price'), '99');
      await _tap(tester, _key('session-product-save'));
      expect(
        find.textContaining('Someone changed this product'),
        findsOneWidget,
      );
      expect((await repo.products('ws-1')).single.priceMinor, 12000);
    },
  );

  testWidgets(
    '#4799: a share membership and a pass valid for months are named by their terms and never open this sheet',
    (tester) async {
      const share = SessionProduct(
        id: 'p-share',
        kind: SessionProductKind.membership,
        name: 'Half the month',
        priceMinor: 19000,
        currency: 'EUR',
        quotaPeriod: SessionQuotaPeriod.month,
        unit: 'half_day',
        validity: Validity.none,
        sharePct: 50,
        feeRule: 'share_band',
      );
      const months = SessionProduct(
        id: 'p-months',
        kind: SessionProductKind.sessionPass,
        name: 'Ten in six months',
        sessions: 10,
        priceMinor: 12000,
        currency: 'EUR',
        validity: Validity.months,
        validityMonths: 6,
      );
      await _pump(
        tester,
        products: InMemorySessionProducts(products: {'ws-1': [share, months, _ten]}),
      );
      expect(find.textContaining("of the month's open half days"), findsOneWidget);
      expect(find.textContaining('Unlimited'), findsNothing);
      expect(find.textContaining('valid 6 months'), findsOneWidget);
      expect(find.textContaining('valid 0 days'), findsNothing);
      expect(find.textContaining('passes and memberships catalogue'), findsNWidgets(2));

      await tester.tap(_key('session-product-open-p-months'));
      await tester.pump();
      expect(_key('session-product-name'), findsNothing, reason: 'its terms are not this sheet\'s');
      await _tap(tester, _key('session-product-open-p-ten'));
      expect(_key('session-product-name'), findsOneWidget, reason: 'a plain pass still opens');
    },
  );

  testWidgets('the list and the sheet fit a phone', (tester) async {
    await _pump(
      tester,
      size: _phone,
      products: InMemorySessionProducts(
        products: {
          'ws-1': [_ten],
        },
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(_key('session-product-add'));
    await tester.pumpAndSettle();
    await _tap(tester, _key('session-product-kind-membership'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('#4794 products reflow from a phone list to a desk grid and back', (tester) async {
    const five = SessionProduct(
      id: 'p-five',
      kind: SessionProductKind.sessionPass,
      name: 'Five classes',
      sessions: 5,
      validityDays: 90,
      priceMinor: 6500,
      currency: 'EUR',
    );
    await _pump(tester, size: _phone, products: InMemorySessionProducts(products: {'ws-1': [_ten, five]}));

    // A resize settles in a few bounded frames.
    Future<void> frames() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Offset position(String name) => tester.getTopLeft(find.text(name));
    for (final size in [_phone, const Size(1600, 960), _phone]) {
      tester.view.physicalSize = size;
      await frames();
      expect(tester.takeException(), isNull);
      final ten = position('Ten classes');
      final fiveAt = position('Five classes');
      if (size == _phone) {
        expect(ten.dx, fiveAt.dx);
        expect(ten.dy, isNot(fiveAt.dy));
      } else {
        expect(ten.dy, fiveAt.dy);
        expect(ten.dx, isNot(fiveAt.dx));
      }
    }
  });
}
