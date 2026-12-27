// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of the figures of the sites: the table and the cards, what is not placed, the notes, and what it does when the
// read fails, when the business, the functions or the rights change, and when there is nothing to compare.
import 'dart:async';

import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/kit/kit_card.dart' show QuietLine;
import 'package:deskilo/features/workspace/data/supabase_site_figures.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/site.dart';
import 'package:deskilo/features/workspace/domain/site_figures.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/screens/site_figures_page.dart';
import 'package:deskilo/features/workspace/providers/site_figures_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../fixtures/site_figures_answer.dart';
import '../../helpers/pump_app.dart';

/// Answers with [answer], and keeps what it was asked.
class _Server implements SiteFiguresRepository {
  final asked = <String>[];
  Future<SiteFigures> Function(String workspaceId) answer = (_) async => siteFiguresFromJson(siteFiguresAnswer());

  @override
  Future<SiteFigures> read(String workspaceId, BiPeriod period) {
    asked.add('$workspaceId ${monthsOf(period)}');
    return answer(workspaceId);
  }
}

/// What the person who looks on is in and may do; changed by a test and then read again.
class _Look {
  Workspace workspace = const Workspace(id: 'w1', name: 'One', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris', inviteCode: '');
  Set<WorkspaceFeature> features = WorkspaceFeature.values.toSet();
  Set<WorkspacePermission> permissions = WorkspacePermission.values.toSet();
  int sites = 2;
}

/// The page over [server] for [look].
Future<ProviderContainer> _open(
  WidgetTester tester,
  _Server server,
  _Look look, {
  double width = 1440,
  double? textScale,
  Locale? locale,
}) async {
  await pumpApp(
    tester,
    const SiteFiguresPage(),
    size: Size(width, 2400),
    textScale: textScale,
    locale: locale,
    overrides: [
      siteFiguresRepositoryProvider.overrideWithValue(server),
      clockProvider.overrideWithValue(FixedClock(DateTime.utc(2026, 7, 20, 10))),
      currentWorkspaceProvider.overrideWith((ref) async => look.workspace),
      enabledFeaturesSyncProvider.overrideWith((ref) => look.features),
      myPermissionsProvider.overrideWith((ref) => look.permissions),
      sitesProvider.overrideWith(
        (ref) async => [for (var i = 0; i < look.sites; i++) Site(id: 's$i', workspaceId: 'w1', name: 'S$i')],
      ),
    ],
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(SiteFiguresPage)));
}

Finder _key(String key) => find.byKey(ValueKey('site-figures-$key'));

/// Every text in [of], in reading order.
String _texts(WidgetTester tester, Finder of) =>
    tester.widgetList<Text>(find.descendant(of: of, matching: find.byType(Text))).map((t) => t.data ?? '').join(' | ');

void main() {
  testWidgets('the desk has a column for each figure, and one that is absent has none and no word', (tester) async {
    await _open(tester, _Server(), _Look());
    expect(_key('table'), findsOneWidget);
    for (final figure in ['bookings', 'rentals', 'costs', 'hours', 'goods']) {
      expect(_key('column-$figure'), findsOneWidget, reason: figure);
      expect(_key('help-$figure'), findsOneWidget, reason: figure);
    }
    expect(find.textContaining('Classes'), findsNothing);
    expect(find.textContaining('without tax'), findsOneWidget);
    expect(find.textContaining('today and not of the period'), findsOneWidget);
    expect(find.text('Quai (deleted)'), findsOneWidget);
    expect(find.text('Not placed'), findsNWidgets(2), reason: 'the row, and the words about it');
    expect(find.text('Sum'), findsOneWidget);
  });

  testWidgets('two currencies stand one under the other and are never added', (tester) async {
    await _open(tester, _Server(), _Look());
    expect(find.textContaining('1,200.50'), findsOneWidget);
    expect(find.textContaining('300.00'), findsNWidgets(2), reason: 'the site with the dollars, and the sum of the dollars');
    expect(find.textContaining('1,500.50'), findsNothing);
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('at $width px, German, twice the text size, nothing is cut', (tester) async {
      await _open(tester, _Server(), _Look(), width: width, textScale: 2, locale: const Locale('de'));
      expect(tester.takeException(), isNull);
      expect(_key('cards'), findsOneWidget);
      expect(find.text('Quai (gelöscht)'), findsOneWidget);
      expect(find.textContaining('ohne Steuer'), findsOneWidget);
    });
  }

  testWidgets('a phone has a card for each site, what is not placed and the sum', (tester) async {
    await _open(tester, _Server(), _Look(), width: 390);
    expect(_key('table'), findsNothing);
    final card = _texts(tester, _key('site-a'));
    expect(card, allOf(contains('Atelier'), contains('1,000.00'), contains('1.5 h')));
    expect(_texts(tester, _key('not-placed')), contains('20.00'));
    expect(_texts(tester, _key('sum')), contains('1,200.50'));
  });

  testWidgets('the notes: the period runs, an amount is missing, an earlier day; and none without a reason', (tester) async {
    final server = _Server();
    final app = await _open(tester, server, _Look());
    expect(_key('note-not-over'), findsOneWidget);
    expect(_key('note-partly'), findsOneWidget);
    expect(find.textContaining('missing in: Bookings.'), findsOneWidget);
    expect(tester.widget<QuietLine>(_key('note-taken-over')).text, allOf(contains('4'), contains('Jul'), contains('2026')));
    expect(_key('note-empty'), findsNothing);
    server.answer = (_) async => siteFiguresFromJson({
      ...siteFiguresAnswer(),
      'taken_over_on': null,
      'not_over': false,
      'figures': {
        'rentals': (siteFiguresAnswer()['figures']! as Map)['rentals'],
        'goods': (siteFiguresAnswer()['figures']! as Map)['goods'],
      },
    });
    app.invalidate(siteFiguresProvider);
    await tester.pumpAndSettle();
    expect(_key('note-empty'), findsOneWidget, reason: 'the goods are those of today and say nothing of the period');
    for (final note in ['not-over', 'partly', 'taken-over']) {
      expect(_key('note-$note'), findsNothing, reason: note);
    }
  });

  testWidgets('what is not placed says why, figure by figure', (tester) async {
    await _open(tester, _Server(), _Look());
    for (final figure in ['bookings', 'costs', 'goods']) {
      expect(_key('why-$figure'), findsOneWidget, reason: figure);
    }
    expect(_key('why-hours'), findsNothing);
    expect(_key('fix-goods'), findsNothing, reason: 'nobody gave this person a form for it');
  });

  testWidgets('a read that fails says so, and Try again reads it', (tester) async {
    final server = _Server()..answer = (_) => Future.error(StateError('down'));
    await _open(tester, server, _Look());
    expect(_key('retry'), findsOneWidget);
    expect(_key('table'), findsNothing);
    server.answer = (_) async => siteFiguresFromJson(siteFiguresAnswer());
    await tester.tap(_key('retry'));
    await tester.pumpAndSettle();
    expect(_key('table'), findsOneWidget);
  });

  testWidgets('the months: this one first, none ahead, back, and a year', (tester) async {
    final server = _Server();
    await _open(tester, server, _Look());
    expect(server.asked.single, 'w1 (from: 2026-07, to: 2026-07)');
    expect(tester.widget<IconButton>(_key('next')).onPressed, isNull);
    await tester.tap(_key('previous'));
    await tester.pumpAndSettle();
    expect(server.asked.last, 'w1 (from: 2026-06, to: 2026-06)');
    await tester.tap(_key('grain'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Year').last);
    await tester.pumpAndSettle();
    expect(server.asked.last, 'w1 (from: 2026-01, to: 2026-12)');
  });

  testWidgets('another business: the figures of the first are gone before those of the next are here', (tester) async {
    final server = _Server();
    final look = _Look();
    final app = await _open(tester, server, look);
    final next = Completer<SiteFigures>();
    server.answer = (_) => next.future;
    look.workspace = const Workspace(id: 'w2', name: 'Two', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris', inviteCode: '');
    app.invalidate(currentWorkspaceProvider);
    await tester.pump();
    await tester.pump();
    expect(server.asked.last, startsWith('w2 '));
    expect(find.text('Atelier'), findsNothing);
    next.complete(siteFiguresFromJson(siteFiguresAnswer()));
    await tester.pumpAndSettle();
    expect(find.text('Atelier'), findsOneWidget);
  });

  testWidgets('a function that is switched off takes its column away and the figures are read again', (tester) async {
    final server = _Server();
    final look = _Look();
    final app = await _open(tester, server, look);
    look.features = {...look.features}..remove(WorkspaceFeature.stockManagement);
    app.invalidate(enabledFeaturesSyncProvider);
    await tester.pumpAndSettle();
    expect(_key('column-goods'), findsNothing);
    expect(_key('column-bookings'), findsOneWidget);
    expect(server.asked, hasLength(2));
    look.permissions = {};
    app.invalidate(myPermissionsProvider);
    await tester.pumpAndSettle();
    expect(_key('none'), findsOneWidget);
    expect(server.asked, hasLength(2), reason: 'nobody asks for what is not open');
  });

  testWidgets('one site has nothing to compare, and the menu does not offer the page', (tester) async {
    final app = await _open(tester, _Server(), _Look()..sites = 1);
    expect(find.textContaining('only one site'), findsOneWidget);
    expect(app.read(siteFiguresShownProvider), isFalse);
  });

  testWidgets('no figure open: the page says so and the menu does not offer it', (tester) async {
    final app = await _open(tester, _Server(), _Look()..permissions = {WorkspacePermission.useMessages});
    expect(_key('none'), findsOneWidget);
    expect(app.read(siteFiguresShownProvider), isFalse);
  });
}
