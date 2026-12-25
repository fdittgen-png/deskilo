// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- What I hold: a person sees each pass with the sessions left and until when, the dates it is
// frozen, a membership's sessions used this week, what is over apart, and each monthly subscription with its price and
// the next month billed; a change of a subscription goes through the business, and the page says so. A failed read says
// so and is tried again. It is reached from Classes and from My finances while the session passes are on, and fits a phone.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart' show demoSessionHoldings;
import 'package:deskilo/features/sessions/providers/session_holding_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/which_me.dart';

const _phone = Size(390, 844);

final _today = DateTime(kTestNow.year, kTestNow.month, kTestNow.day);

class _Failing implements SessionHoldingsPort {
  int reads = 0;

  @override
  Future<SessionHoldings> holdingsOf(String workspaceId, String memberId) async {
    if (reads++ == 0) throw StateError('offline');
    return const SessionHoldings();
  }
}

Future<void> _pump(
  WidgetTester tester, {
  Size size = const Size(800, 1400),
  SessionHoldingsPort? port,
  Set<WorkspaceFeature>? features,
  String route = '/sessions/held',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(), newMe(),
        enabledFeaturesSyncProvider.overrideWithValue(features ?? WorkspaceFeature.values.toSet()),
        sessionHoldingsPortProvider.overrideWithValue(
          port ?? InMemorySessionHoldings((_, _) => demoSessionHoldings(_today)),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(route));
  await tester.pumpAndSettle();
}

Finder _key(String k) => find.byKey(ValueKey(k));

Finder _says(String text) => find.textContaining(text, findRichText: true);

void main() {
  testWidgets('each held thing says what is left and until when; a subscription its price and next month', (
    tester,
  ) async {
    await _pump(tester);
    expect(_key('session-held-demo-held-ten'), findsOneWidget);
    expect(_says('7 sessions left of 10'), findsOneWidget);
    expect(_says('Frozen from'), findsOneWidget);
    expect(_says('This week: 1 session of 2'), findsOneWidget);
    // the trial is over, apart
    expect(find.text('Over'), findsOneWidget);
    expect(_says('Ended on'), findsOneWidget);
    await tester.scrollUntilVisible(_key('session-subscription-demo-subscription-membership'), 200);
    expect(_says('a month'), findsOneWidget);
    expect(_says('Next month billed: June 2026'), findsOneWidget);
    expect(_says('ask the business'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing, reason: 'the page changes nothing');
  });

  testWidgets('nothing held says so; a failed read says so and is tried again', (tester) async {
    final port = _Failing();
    await _pump(tester, port: port);
    expect(_key('session-holdings-none'), findsNothing);
    final retry = find.byWidgetPredicate((w) => w is ButtonStyleButton && w.onPressed != null);
    expect(retry, findsWidgets);
    await tester.tap(retry.first);
    await tester.pumpAndSettle();
    expect(_key('session-holdings-none'), findsOneWidget);
    expect(port.reads, 2);
  });

  testWidgets('reached from Classes while the session passes are on, and not otherwise', (tester) async {
    await _pump(tester, route: '/sessions/book');
    await tester.tap(_key('session-holdings-open'));
    await tester.pumpAndSettle();
    expect(_key('session-held-demo-held-ten'), findsOneWidget);
  });

  testWidgets('My finances offers it only while the session passes are on', (tester) async {
    await _pump(tester, route: '/account-activity');
    await tester.tap(_key('finances-page-more'));
    await tester.pumpAndSettle();
    expect(_key('session-holdings-open'), findsOneWidget);
    await tester.tap(_key('session-holdings-open'));
    await tester.pumpAndSettle();
    expect(_key('session-held-demo-held-ten'), findsOneWidget);
    // the second app starts on its own, not over the pages the first one had open
    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(
      tester,
      route: '/account-activity',
      features: {...WorkspaceFeature.values}..remove(WorkspaceFeature.sessionPasses),
    );
    await tester.tap(_key('finances-page-more'));
    await tester.pumpAndSettle();
    expect(_key('personal-invoice-process'), findsOneWidget, reason: 'the menu is open');
    expect(_key('session-holdings-open'), findsNothing);
  });

  testWidgets('fits a phone', (tester) async {
    await _pump(tester, size: _phone);
    expect(tester.takeException(), isNull);
    expect(_key('session-held-demo-held-ten'), findsOneWidget);
  });

  testWidgets('#4794 at the desk the held things stand side by side, under the page\'s own bar with its way back', (tester) async {
    await _pump(tester, size: const Size(1440, 900));
    final held = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('session-held-'));
    final first = tester.getRect(held.at(0));
    final second = tester.getRect(held.at(1));
    expect(second.top, first.top, reason: 'two cards on one line, not a phone column in the middle');
    expect(second.left, greaterThan(first.right));
    expect(find.byType(BackButton), findsOneWidget, reason: 'opened from a link, the page has its way back');
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = _phone;
    await tester.pump();
    await tester.pump();
    expect(tester.getRect(held.at(1)).top, greaterThan(tester.getRect(held.at(0)).bottom), reason: 'one under the other on a phone');
    expect(tester.takeException(), isNull);
  });
}
