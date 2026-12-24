// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The layer over an app it knows nothing of: it points at the control of the
// step, opens the step's page, never leaves typed work without a question, and
// costs the app nothing while nothing happens.

import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'device_time.dart';
import 'invented_app.dart';

Finder _key(String name) => find.byKey(ValueKey('guide-host-$name'));

/// Where the ring is on the screen; null while there is none.
Rect? _ring(WidgetTester tester) {
  final ring = find.byType(GuideAttention);
  return ring.evaluate().isEmpty
      ? null
      : tester.widget<GuideAttention>(ring).target;
}

/// Lets the guide look for the control again and come to rest.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump(controlSearchPause);
  await tester.pumpAndSettle();
}

/// Counts the searches: a search for a control asks every widget for its key,
/// and nothing else asks this one while its page is not built again.
class _Probe extends StatelessWidget {
  const _Probe(this.onAsked);

  /// Called each time the key is asked for.
  final VoidCallback onAsked;

  @override
  Key? get key {
    onAsked();
    return null;
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// A switch of the app that has nothing to do with the guide.
class _Lamp extends StatefulWidget {
  const _Lamp();

  @override
  State<_Lamp> createState() => _LampState();
}

class _LampState extends State<_Lamp> {
  bool _on = false;

  @override
  Widget build(BuildContext context) =>
      Switch(value: _on, onChanged: (on) => setState(() => _on = on));
}

void main() {
  testWidgets('without a guide there is nothing over the app', (tester) async {
    final shop = InventedShop();
    await shop.show(tester);
    expect(find.byType(GuidePane), findsNothing);
    expect(_ring(tester), isNull);
  });

  testWidgets('the ring follows the control of the step', (tester) async {
    final shop = InventedShop();
    await shop.show(tester);
    shop.session.start([payStep]);
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('pay'));
    expect(_ring(tester), tester.getRect(button));

    shop.scroll.jumpTo(150);
    await tester.pump();
    await tester.pump();
    expect(tester.getRect(button).top, 250);
    expect(_ring(tester), tester.getRect(button));

    // Another page came by itself: the control is said to be missing.
    shop.navigator.page.value = '/shed';
    await _settle(tester);
    expect(_ring(tester), isNull);
    expect(_key('not-on-screen'), findsOneWidget);
    await shop.end(tester);
  });

  testWidgets('"show me" opens the other page and shows its control', (
    tester,
  ) async {
    final shop = InventedShop();
    await shop.show(tester);
    shop.session.start([payStep, fetchStep]);
    await tester.pumpAndSettle();
    await tester.tap(_key('skip'));
    await _settle(tester);
    expect(_ring(tester), isNull);

    await tester.tap(_key('show-me'));
    await _settle(tester);
    expect(shop.navigator.page.value, '/shed');
    expect(shop.session.openings, [('fetch', '/shed')]);
    expect(_ring(tester), tester.getRect(find.byKey(const ValueKey('tools'))));

    // Asked again beside the control, the page need not be opened anew.
    await tester.tap(_key('show-me'));
    await _settle(tester);
    expect(shop.navigator.atControl, [false, true]);
    await shop.end(tester);
  });

  testWidgets('a page with something typed on it asks first', (tester) async {
    final shop = InventedShop();
    await shop.show(tester);
    shop.session.start([fetchStep]);
    shop.navigator.typed = true;
    await tester.pumpAndSettle();

    await tester.tap(_key('show-me'));
    await tester.pump();
    expect(shop.navigator.page.value, '/store');
    shop.navigator.question!.complete(false);
    await _settle(tester);
    expect(shop.navigator.page.value, '/store');
    expect(shop.session.openings, isEmpty);

    await tester.tap(_key('show-me'));
    await tester.pump();
    shop.navigator.question!.complete(true);
    await _settle(tester);
    expect(shop.navigator.page.value, '/shed');
    expect(shop.session.openings, [('fetch', '/shed')]);
    expect(_ring(tester), isNotNull);
    await shop.end(tester);
  });

  testWidgets('a paused guide says why, points at nothing and goes on', (
    tester,
  ) async {
    final shop = InventedShop();
    await shop.show(tester);
    shop.session.start([payStep]);
    await tester.pumpAndSettle();
    shop.session.pause(GuidePauseReason.businessChanged, elsewhere: 'Mill');
    await tester.pumpAndSettle();
    expect(_key('paused-businessChanged'), findsOneWidget);
    expect(_ring(tester), isNull);
    expect(tester.widget<GuidePane>(find.byType(GuidePane)).canResume, isFalse);

    shop.session.pause(GuidePauseReason.businessChanged);
    await tester.pumpAndSettle();
    await tester.tap(_key('resume'));
    await _settle(tester);
    expect(_ring(tester), isNotNull);
    await shop.end(tester);
  });

  testWidgets('another help speaks first', (tester) async {
    final shop = InventedShop();
    await shop.show(tester);
    shop.session.start([payStep]);
    shop.blocked.value = true;
    await tester.pumpAndSettle();
    expect(_key('blocked'), findsOneWidget);
    expect(_ring(tester), isNull);
    shop.blocked.value = false;
    await tester.pumpAndSettle();
    expect(_ring(tester), isNotNull);
    await shop.end(tester);
  });

  testWidgets('a record nobody opened is asked for; its list is offered', (
    tester,
  ) async {
    final shop = InventedShop();
    await shop.show(tester);
    shop.session.start([parcelStep]);
    await tester.pumpAndSettle();
    expect(find.text('w-open-record /parcel/:id'), findsOneWidget);
    expect(
      tester.widget<GuidePane>(find.byType(GuidePane)).entry,
      '/store',
    );
    await shop.end(tester);
  });

  testWidgets('an app without a navigator is offered no page', (tester) async {
    final shop = InventedShop();
    await shop.show(tester, pages: false);
    shop.session.start([payStep]);
    await tester.pumpAndSettle();
    expect(tester.widget<GuidePane>(find.byType(GuidePane)).entry, isNull);
    expect(_ring(tester), isNotNull);
    await shop.end(tester);
  });

  testWidgets('the next guide begins unfolded', (tester) async {
    final shop = InventedShop();
    await shop.show(tester);
    shop.session.start([payStep]);
    await tester.pumpAndSettle();
    await tester.tap(_key('minimize'));
    await tester.pumpAndSettle();
    expect(find.byType(GuidePane), findsNothing);
    expect(find.byType(GuideBubble), findsOneWidget);
    shop.session.close();
    await tester.pumpAndSettle();
    shop.session.start([payStep]);
    await tester.pumpAndSettle();
    expect(find.byType(GuidePane), findsOneWidget);
    await shop.end(tester);
  });

  group('what a running guide costs', () {
    /// Runs [body] while the guide is at [step] and has come to rest; the
    /// answers of [body]'s argument are the builds and searches since then.
    Future<void> measured(
      WidgetTester tester,
      InventedShop shop,
      Future<void> Function(({int builds, int searches}) Function() cost) body,
    ) async {
      var builds = 0, searches = 0;
      await shop.show(
        tester,
        below: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [const _Lamp(), _Probe(() => searches++)],
        ),
      );
      await watchingBuilds(
        (built) {
          if (built is GuideHost) builds++;
        },
        () async {
          shop.session.start([payStep]);
          await tester.pump();
          await liveFor(tester, const Duration(seconds: 12));
          expect(builds, greaterThan(0));
          expect(searches, greaterThan(0));
          builds = searches = 0;
          await body(() => (builds: builds, searches: searches));
        },
      );
      await shop.end(tester);
    }

    testWidgets('ten taps beside it: a look after each, no build', (
      tester,
    ) async {
      final shop = InventedShop();
      await measured(tester, shop, (cost) async {
        // The place is looked up once: a finder asks for the keys as well.
        final lamp = tester.getCenter(find.byType(Switch));
        final before = cost();
        for (var i = 0; i < 10; i++) {
          await tester.tapAt(lamp);
          shop.session.unheard();
          await liveFor(tester, const Duration(seconds: 2));
        }
        final after = cost();
        expect((
          builds: after.builds - before.builds,
          searches: after.searches - before.searches,
        ), (builds: 0, searches: 10));
      });
    });

    for (final page in ['/store', '/shed']) {
      testWidgets('ten quiet seconds on $page: nothing', (tester) async {
        final shop = InventedShop()..navigator.page.value = page;
        await measured(tester, shop, (cost) async {
          final frames = await liveFor(tester, const Duration(seconds: 10));
          expect(cost(), (builds: 0, searches: 0));
          expect(frames, 0);
        });
      });
    }
  });
}
