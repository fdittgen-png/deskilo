// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The banner that leads back to the setup guide says the first goal of the
// business in the guide's own words, how many of the steps before it are done
// and the next one, and is gone once the goal is reached.
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart';
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setup_resume_banner.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

/// A freelancer's setup with the steps in [set] done, its first invoice sent
/// or not.
SetupStatus _status({Set<String> set = const {}, bool reached = false}) => SetupStatus.fromJson({
  'first_goal': {
    'goal': 'invoice',
    'steps': ['legal_identity', 'payment_methods'],
    'reached': reached,
  },
  'steps': [
    for (final id in ['legal_identity', 'payment_methods'])
      {
        'step': id,
        'milestone': 'invoice',
        'required': true,
        'state': set.contains(id) ? 'ready' : 'needs_configuration',
        'value': set.contains(id) ? 'set' : 'missing',
        'route': '/setup/step/$id',
      },
  ],
  // the milestones are far from done: they no longer decide
  'milestones': [
    {'milestone': 'invoice', 'applies': true, 'required': 9, 'ready': 3, 'reached': false},
  ],
});

final _banner = find.byKey(const ValueKey('setup-resume-banner'));

/// Shows the banner as the overview does, over a guide that is an empty page.
Future<ProviderContainer> _pump(WidgetTester tester, FakeLocalSetupRepository server, {String locale = 'en'}) async {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Consumer(
          builder: (_, ref, _) => Scaffold(
            body: Column(children: [?setupResumeBannerFor(ref, 'ws-1', configures: true)]),
          ),
        ),
      ),
      GoRoute(path: '/setup', builder: (_, _) => Scaffold(appBar: AppBar(), body: const Text('guide'))),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(localSetup: server),
        enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.setupGuide}),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(Navigator).first));
}

/// Tells [container] that [table] changed, as a page's own save does.
void _saved(ProviderContainer container, String table) {
  for (final p in container.read(invalidationLookupProvider)(table).providers) {
    container.invalidate(p);
  }
}

void main() {
  testWidgets('before the goal it says the goal, none of two done and the first step', (tester) async {
    await _pump(tester, FakeLocalSetupRepository(status: _status()));
    expect(find.descendant(of: _banner, matching: find.text('Send your first invoice')), findsOneWidget);
    expect(find.textContaining('0 of 2 done · Next: '), findsOneWidget);
    expect(find.textContaining('of 9'), findsNothing);
  });

  for (final (locale, goal, progress) in [
    ('de', 'Verschicken Sie Ihre erste Rechnung', '1 von 2 erledigt · Als Nächstes: '),
    ('fr', 'Envoyez votre première facture', '1 sur 2 fait · Ensuite : '),
  ]) {
    testWidgets('one of two done, in $locale', (tester) async {
      await tester.runAsync(() => AppLocalizations.delegate.load(Locale(locale)));
      await _pump(tester, FakeLocalSetupRepository(status: _status(set: {'legal_identity'})), locale: locale);
      expect(find.text(goal), findsOneWidget);
      expect(find.textContaining(progress), findsOneWidget);
    });
  }

  testWidgets('both done, it says that all is ready', (tester) async {
    await _pump(tester, FakeLocalSetupRepository(status: _status(set: {'legal_identity', 'payment_methods'})));
    expect(find.text('Send your first invoice'), findsOneWidget);
    expect(find.text('Everything is ready'), findsOneWidget);
  });

  testWidgets('the goal reached, it is gone, although steps are open', (tester) async {
    await _pump(tester, FakeLocalSetupRepository(status: _status(reached: true)));
    expect(_banner, findsNothing);
  });

  testWidgets("a step's own save moves the banner under the guide on", (tester) async {
    final server = FakeLocalSetupRepository(status: _status());
    final container = await _pump(tester, server);
    await tester.tap(find.byKey(const ValueKey('setup-resume-open')));
    await tester.pumpAndSettle();
    expect(find.text('guide'), findsOneWidget);
    server.status = _status(set: {'legal_identity'});
    _saved(container, 'workspaces');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 of 2 done · Next: '), findsOneWidget);
  });

  testWidgets('the first invoice, sent from any page, ends the banner', (tester) async {
    final server = FakeLocalSetupRepository(status: _status(set: {'legal_identity', 'payment_methods'}));
    final container = await _pump(tester, server);
    expect(_banner, findsOneWidget);
    server.status = _status(set: {'legal_identity', 'payment_methods'}, reached: true);
    _saved(container, 'invoices');
    await tester.pumpAndSettle();
    expect(_banner, findsNothing);
  });
}
