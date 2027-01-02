// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Looking at the Demo changes nothing. A business is opened three times, each time in a new Demo, and its pages with figures
// and the lists behind them are visited in three different orders. After every page the records of the business are the ones
// of its first moment (ids, numbers, amounts, matches, series, bookings, the counts of the stock), and a page says the same words whichever pages
// were seen before it.
import 'dart:io';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_house_reveal.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/routing/demo_space_stock_kit.dart';
import 'package:deskilo/core/help/help_hint.dart';
import 'package:deskilo/features/stock/domain/stock_cycle_counts.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderSliver, RenderViewportBase;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'demo_journey.dart';
import 'provider_log.dart';

/// The pages with figures, Overview, Invoices, the state of the money, the stock and What needs you, and between them the
/// lists behind those figures: quotes, orders, appointments and the counts of the stock that are due.
const _pages = [
  '/workspace-overview',
  '/money/quotes',
  '/invoices',
  '/money/status',
  '/money/orders',
  '/stock',
  '/stock/cycle-counts',
  '/calendar',
  '/attention',
];

/// The names of the businesses each test file of test/core/demo walks, by file. They are read from the calls of
/// [demoPagesInThreeOrders] that stand in the files: a list kept beside them could name a business that no file walks.
Map<String, List<String>> demoWalksByFile() {
  final call = RegExp(r'\bdemoPagesInThreeOrders\(\s*const \[([^\]]*)\]');
  final key = RegExp(r'\bDemoSpaceKey\.(\w+)');
  final files = [
    for (final f in Directory('test/core/demo').listSync(recursive: true))
      if (f is File && f.path.endsWith('_test.dart')) f,
  ]..sort((a, b) => a.path.compareTo(b.path));
  final walks = <String, List<String>>{};
  for (final file in files) {
    // a call that is commented out walks nothing
    final code = file.readAsLinesSync().where((l) => !l.trimLeft().startsWith('//')).join('\n');
    final names = [
      for (final c in call.allMatches(code))
        for (final k in key.allMatches(c[1]!)) k[1]!,
    ];
    if (names.isNotEmpty) walks[file.path] = names;
  }
  return walks;
}

/// Three ways through them: the figures before the lists, after them and between them.
final _orders = [
  _pages,
  _pages.reversed.toList(),
  [
    for (final n in const [6, 2, 8, 0, 3, 5, 7, 1, 4]) _pages[n],
  ],
];

/// What stands in the business [key]: its records by id with their amounts and states, and the next number of each series.
Future<Map<String, Object>> demoRecordsOf(
  DemoFixture fixture,
  DemoSpaceKey key,
) async {
  final space = fixture.space(key);
  final money = space.money;
  final counts = switch (key) {
    // the two that keep stock
    DemoSpaceKey.home ||
    DemoSpaceKey.shop => DemoStocks.on(fixture).at(key).cycleCounts,
    _ => null,
  };
  return {
    'invoices': [
      for (final i in money.invoices)
        (i.id, i.number, i.totalCents, i.memberName),
    ],
    'ledger': [for (final e in money.ledger) (e.id, e.memberId, e.amountCents)],
    'matches': [
      for (final e in money.invoiceMatchesStore.entries)
        (e.key, e.value.resolution),
    ],
    'payments used': {
      for (final e in money.usedPaymentCents.entries) e.key: e.value,
    },
    'payments announced': [for (final p in money.paymentIntents) p.id],
    'series': {
      for (final e in money.numberSequences.entries) e.key: e.value.nextValue,
    },
    'decisions': [for (final e in space.events.events) (e.id, e.status)],
    'bookings': [
      for (final r in space.reservations.reservations)
        (r.id, r.status, r.startsAt, r.endsAt),
    ],
    'members': [
      for (final m in [
        space.workspaces.myMember,
        ...space.workspaces.otherMembers,
      ])
        m.id,
    ]..sort(),
    'counts of the stock': [
      for (final t
          in await counts?.tasks(key.id) ?? const <CountTaskSummary>[]) ...[
        (t.taskId, t.state, t.dueOn),
        for (final l in (await counts!.task(key.id, t.taskId)).lines)
          (l.lineId, l.itemId, l.lotId, l.locationId, l.state),
      ],
    ],
  };
}

/// Every word the page shows or holds below its fold, in order; not what a page under it or beside it, which was seen
/// before, still keeps, nor the notice that an earlier page is switched off, nor the card whose tip changes with each
/// visit.
List<String> demoWordsShown() {
  final words = <String>[];
  void visit(Element e) {
    if (e.widget is SnackBar || e.widget is HelpHint) return;
    if (e.widget case final Text text) {
      words.add(text.data ?? text.textSpan?.toPlainText() ?? '');
      return;
    }
    // what a list holds below the fold is not on the screen, but it is on the page
    final list =
        e is RenderObjectElement &&
        (e.renderObject is RenderSliver ||
            e.renderObject is RenderViewportBase);
    list ? e.visitChildren(visit) : e.debugVisitOnstageChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
  return words;
}

/// What [now] says otherwise than [first]; empty where they say the same in the same order.
List<String> _otherwise(List<String> first, List<String> now) {
  if (listEquals(first, now)) return const [];
  final gone = [...first], come = <String>[];
  for (final words in now) {
    if (!gone.remove(words)) come.add(words);
  }
  return [
    for (final w in gone) 'no more: $w',
    for (final w in come) 'new: $w',
    if (gone.isEmpty && come.isEmpty) 'another order',
  ];
}

/// Waits until the page has read what it shows: nothing stands over it, nothing on it says that it is loading, and its words
/// stay as they are for half a second. The Demo keeps timers and streams alive, so it never settles.
Future<List<String>> _read(WidgetTester tester) async {
  var said = const <String>[];
  for (var still = 0, frame = 0; still < 5 && frame < 100; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
    final now = demoWordsShown();
    final ready =
        find.byKey(const ValueKey('boot-splash')).evaluate().isEmpty &&
        find.byType(ProgressIndicator).evaluate().isEmpty;
    still = ready && listEquals(now, said) ? still + 1 : 0;
    said = now;
  }
  return said;
}

/// Who may look at the business [key] of a new Demo: everybody of the cast who belongs to it, but not the tablet at the
/// door, which has one page of its own.
Future<List<DemoPersona>> _whoLooks(DemoSpaceKey key) async {
  final fixture = DemoFixture.build();
  final people = fixture.space(key).workspaces;
  final ids = {people.myMember.id, for (final m in people.otherMembers) m.id};
  return [
    for (final p in DemoPersona.values)
      if (p != DemoPersona.kiosk && ids.contains(p.memberId)) p,
  ];
}

/// Declares the walk of each business in [keys], as everybody of the cast who belongs to it. A test file writes its
/// businesses into the call, as a constant list: [demoWalksByFile] reads them there.
void demoPagesInThreeOrders(List<DemoSpaceKey> keys) {
  for (final key in keys) {
    testWidgets('${key.name}: the same figures in every order of its pages', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Map<String, Object>? atFirst;
      final people = await _whoLooks(key);
      expect(people, isNotEmpty);
      for (final person in people) {
        final firstSaid = <String, List<String>>{};
        for (final order in _orders) {
          final journey = DemoJourney.start(persona: person);
          // the house abroad stands in no list before the visitor added it
          if (key == DemoSpaceKey.house) await revealDemoHouse(journey.fixture);
          journey.root
              .read(pendingDemoLinkProvider.notifier)
              .hold(DemoLink(persona: person, workspaceId: key.id));
          await tester.pumpWidget(
            UncontrolledProviderScope(
              key: UniqueKey(),
              container: journey.root,
              child: const DeskiloRoot(),
            ),
          );
          await _read(tester);
          final app = ProviderScope.containerOf(
            tester.element(find.byType(DeskiloApp)),
          );
          expect(
            app.read(currentWorkspaceProvider).value?.id,
            key.id,
            reason: person.name,
          );
          expect(journey.persona, person);
          Future<void> sameRecords(String when) async {
            final now = await demoRecordsOf(journey.fixture, key);
            atFirst ??= now;
            for (final what in now.keys) {
              expect(
                now[what],
                atFirst![what],
                reason: '$what $when, as ${person.name}',
              );
            }
          }

          await sameRecords('when the Demo opens');
          for (final page in order) {
            app.read(routerProvider).go(page);
            final said = await _read(tester);
            await sameRecords('after reading $page in the order $order');
            expect(
              _otherwise(firstSaid.putIfAbsent(page, () => said), said),
              isEmpty,
              reason: '$page in the order $order, as ${person.name}',
            );
          }
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          journey.dispose();
          // three people open the house in London nine times in one test: each of the nine kept its years of records until then
          ProviderLog.emptyWithinTest();
        }
      }
    });
  }
}
