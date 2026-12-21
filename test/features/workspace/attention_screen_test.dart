// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1247 — the decision surface, as a person meets it.
//
// The ranking itself is pinned on plain Dart in
// `attention_ranking_test.dart`; this is the screen: that the order
// survives to the list, that the empty state is an ANSWER rather than
// an empty list, and that one line stands for a whole decision.
//
// The flag is Platform and OFF by default, so these switch it on
// explicitly — which is also the proof that a space which never asked
// for the surface does not get one.
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_labels.dart';
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:deskilo/features/workspace/presentation/screens/attention_screen.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

final _now = DateTime.utc(2026, 9, 19, 12);

// Each kind carries a different event so the rendered order is readable
// off the titles.
const _subjectOf = {
  AttentionKind.money: 'service_charge',
  AttentionKind.person: 'member_join',
  AttentionKind.work: 'quota',
  AttentionKind.month: 'expense',
  AttentionKind.instance: 'payment',
  AttentionKind.configuration: 'reservation',
};

Attention _item(AttentionKind kind, {int days = 0, int count = 1}) => Attention(
      kind: kind,
      subject: _subjectOf[kind]!,
      action: AttentionAction.decide,
      waitingSince: _now.subtract(Duration(days: days)),
      count: count,
    );

// A phone: the lines are the records table's cards (#4795); the desk's
// table is read by its own test below.
Future<void> _pump(
  WidgetTester tester,
  List<Attention> items, {
  Size size = const Size(400, 1400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(),
        // The ranking is the provider's job and is tested there; the
        // screen is handed a settled list so its own behaviour is what
        // fails when something here breaks.
        attentionProvider.overrideWith((ref) async => rankAttention(items)),
      ],
      child: const MaterialApp(home: AttentionScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('nothing waiting is an answer, not an empty list',
      (tester) async {
    await _pump(tester, const []);

    expect(find.byKey(AttentionScreen.emptyKey), findsOneWidget);
    expect(find.text('Nothing needs you'), findsOneWidget);
    expect(find.byKey(AttentionScreen.listKey), findsNothing,
        reason: 'an empty list leaves a person to work out whether it is '
            'empty because everything is done or because something '
            'failed');
  });

  testWidgets('the order a person meets them is the ranked order',
      (tester) async {
    // Handed in backwards, so a screen that ignored the ranking would
    // show them backwards.
    await _pump(tester, [
      _item(AttentionKind.configuration),
      _item(AttentionKind.month),
      _item(AttentionKind.money),
    ]);

    final rows = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .map((t) => (t.title! as Text).data)
        .toList();

    expect(rows, ['Decide: Service', 'Decide: Expense', 'Decide: Reservation'],
        reason: 'by what the delay costs — cash first, then a month that '
            'closes, then configuration that is not doing what it says');
  });

  testWidgets('one line stands for a whole decision', (tester) async {
    await _pump(tester, [
      Attention(
        kind: AttentionKind.month,
        subject: 'invoicing',
        action: AttentionAction.issue,
        waitingSince: _now,
        count: 7,
      ),
    ]);

    expect(find.byType(ListTile), findsOneWidget,
        reason: 'issue for 7 members is ONE decision, not seven lines');
    expect(find.textContaining('7'), findsOneWidget);
  });

  testWidgets('nothing on it is a number nobody can act on',
      (tester) async {
    // The rule the design turns on: occupancy, balances and unread
    // counts stay on the screens that own them. The surface has no way
    // to show them — there is no kind for them — and this is the
    // assertion that says so out loud.
    expect(
      AttentionKind.values.map((k) => k.name),
      ['money', 'person', 'work', 'month', 'instance', 'configuration'],
      reason: 'six kinds, each of them something somebody must decide '
          'or act on. A seventh for "information" is the change this test '
          'exists to make somebody argue for',
    );
  });

  testWidgets('every line reads as a sentence, never as a wire word', (
    tester,
  ) async {
    // #2326: the demo showed `decide` / `service_charge` and `admit` /
    // `members`. Each action, and each event type, must reach a label.
    await _pump(tester, [
      Attention(
        kind: AttentionKind.person,
        subject: 'members',
        action: AttentionAction.admit,
        waitingSince: _now,
        count: 2,
      ),
      Attention(
        kind: AttentionKind.month,
        subject: 'invoicing',
        action: AttentionAction.issue,
        waitingSince: _now,
        count: 3,
      ),
      _item(AttentionKind.money),
    ]);

    final texts = tester
        .widgetList<Text>(
          find.descendant(of: find.byType(ListTile), matching: find.byType(Text)),
        )
        .map((t) => t.data!)
        .toList();
    expect(texts, contains('Admit 2 people asking to join'));
    expect(texts, contains('Invoice 3 members for the month'));
    expect(texts, contains('Decide: Service'));
    for (final text in texts) {
      expect(
        text,
        isNot(matches(RegExp(r'\b[a-z]+_[a-z_]+\b'))),
        reason: 'snake_case is a wire word: $text',
      );
      expect(
        text,
        isNot(matches(RegExp(r'\b[a-z]+[A-Z][A-Za-z]*\b'))),
        reason: 'camelCase is an enum name: $text',
      );
    }
  });

  testWidgets('the stock, people and assistant lines read as sentences, '
      'and so does a part of them not read', (tester) async {
    Attention line(AttentionKind kind, AttentionAction action, int count) =>
        Attention(
          kind: kind,
          subject: action.name,
          action: action,
          count: count,
        );
    await _pump(tester, [
      line(AttentionKind.work, AttentionAction.reorderStock, 2),
      line(AttentionKind.work, AttentionAction.approveStockCounts, 1),
      line(AttentionKind.work, AttentionAction.makeStockCounts, 3),
      line(AttentionKind.work, AttentionAction.receiveTransfers, 2),
      line(AttentionKind.person, AttentionAction.answerRightsRequests, 1),
      line(AttentionKind.person, AttentionAction.answerLinkRequests, 2),
      line(AttentionKind.configuration, AttentionAction.renewAssistantAccess, 1),
      const Attention.unread('stockTransfers'),
    ]);
    final texts = tester
        .widgetList<Text>(
          find.descendant(of: find.byType(ListTile), matching: find.byType(Text)),
        )
        .map((t) => t.data!)
        .toList();
    expect(
      texts,
      containsAll([
        'Order 2 items at their reorder point',
        'Approve or reject 1 stock count',
        'Make 3 cycle counts that are due',
        'Receive 2 transfers on their way',
        'Answer 1 personal data request',
        'Confirm or refuse 2 links other businesses asked for',
        'Your assistant access ends soon: ask for it again',
        'The transfers on their way could not be read',
      ]),
    );
  });

  test('every event type has a label of its own', () {
    // A new EventType without a label would print its wire name on this
    // surface; the switch is exhaustive, and this proves no arm falls
    // back to the name.
    for (final type in EventType.values) {
      final label = eventTypeLabel(englishL10n, type);
      expect(label, isNot(type.dbName), reason: type.name);
      expect(label, isNot(type.name), reason: type.name);
      expect(label, isNot(contains('_')), reason: type.name);
    }
  });

  test('#3067 — every event action has a verb of its own', () {
    for (final action in EventAction.values) {
      expect(eventActionLabel(englishL10n, action), isNotEmpty,
          reason: action.name);
    }
  });

  testWidgets('#4825 -- a decision names its subject: how much, beside since when', (
    tester,
  ) async {
    await _pump(tester, [
      Attention(
        kind: AttentionKind.money,
        subject: 'expense',
        action: AttentionAction.decide,
        waitingSince: _now,
        about: (memberId: 'member-2', amountMinor: 2450, on: null),
      ),
    ]);
    final tile = tester.widget<ListTile>(find.byType(ListTile));
    expect((tile.title! as Text).data, 'Decide: Expense');
    final about = tester.widget<Text>(
      find.descendant(of: find.byType(AttentionAbout), matching: find.byType(Text)),
    );
    expect(about.data, contains('24.50'));
  });

  testWidgets('#4795 -- at the desk the decisions are a table in the ranked order', (
    tester,
  ) async {
    await _pump(tester, [
      _item(AttentionKind.configuration),
      _item(AttentionKind.money),
    ], size: const Size(1000, 1400));

    expect(find.byType(ListTile), findsNothing);
    final first = tester.getTopLeft(find.byKey(AttentionScreen.rowKeyFor(0)));
    final second = tester.getTopLeft(find.byKey(AttentionScreen.rowKeyFor(1)));
    expect(
      tester.widget<Text>(find.byKey(AttentionScreen.rowKeyFor(0))).data,
      'Decide: Service',
    );
    expect(first.dy, lessThan(second.dy));
  });

  testWidgets('a tap opens the screen where the decision is made', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final opened = <String>[];
    final router = GoRouter(
      initialLocation: '/attention',
      routes: [
        GoRoute(
          path: '/attention',
          builder: (context, state) => const AttentionScreen(),
        ),
        for (final path in ['/events', '/members', '/invoicing/wizard'])
          GoRoute(
            path: path,
            builder: (context, state) {
              opened.add(path);
              return const Scaffold();
            },
          ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(),
          attentionProvider.overrideWith(
            (ref) async => [
              Attention(
                kind: AttentionKind.person,
                subject: 'members',
                action: AttentionAction.admit,
                waitingSince: _now,
              ),
            ],
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();

    expect(opened, ['/members']);
    Attention line(AttentionAction a, {String? route}) => Attention(
          kind: AttentionKind.person,
          subject: '',
          action: a,
          waitingSince: _now,
          route: route,
        );
    expect(attentionRoute(line(AttentionAction.decide)), '/events');
    expect(attentionRoute(line(AttentionAction.issue)), '/invoicing/wizard');
    expect(attentionRoute(line(AttentionAction.setUp, route: '/roles')),
        '/roles',
        reason: 'a setup step opens where the server says it is set up');
  });

  testWidgets('configuration lines name the step and the prerequisite',
      (tester) async {
    // #2332 — held-back capabilities and required setup steps.
    await _pump(tester, [
      Attention(
        kind: AttentionKind.configuration,
        subject: 'member_permissions',
        action: AttentionAction.setUp,
        waitingSince: _now,
        route: '/roles',
      ),
      // #2867 — a step of the setup guide, by its own title.
      Attention(
        kind: AttentionKind.configuration,
        subject: 'places',
        action: AttentionAction.setUpStep,
        waitingSince: _now,
        route: '/editor',
      ),
      Attention(
        kind: AttentionKind.configuration,
        subject: 'invoicing',
        action: AttentionAction.unblock,
        waitingSince: _now,
        count: 2,
        route: '/features',
      ),
    ]);
    final titles = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .map((t) => (t.title! as Text).data)
        .toList();
    expect(titles, contains('Set up: What members may do'));
    expect(titles, contains('Set up: Places on the plan'));
    expect(titles.any((t) => t!.startsWith('2 switched-on features wait for')),
        isTrue,
        reason: '$titles');
  });
}
