// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The menu entry of What needs you carries the number of its lines, the same
// number its page's summary says. The count is its own shared source: it
// reads the list once and lets it go, takes the list's answers while a page
// keeps it live, and is read again only when it is invalidated. So a save of
// the business on any other page reads no source, and a cold start costs no
// more requests than one that opens the Overview.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/attention_wiring.dart';
import 'package:deskilo/app/shell/shell_branch.dart';
import 'package:deskilo/app/shell/shell_drawer.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/widgets/attention_lines.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/attention_sources.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override, ProviderListenable;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/test_workspace_context.dart';

final _now = DateTime.utc(2026, 12, 21, 9);

/// Three lines of work and one part that could not be read.
final _lines = rankAttention([
  Attention(
    kind: AttentionKind.person,
    subject: 'members',
    action: AttentionAction.admit,
    waitingSince: _now,
    count: 2,
  ),
  Attention(
    kind: AttentionKind.work,
    subject: 'reorderStock',
    action: AttentionAction.reorderStock,
    waitingSince: _now,
  ),
  Attention(
    kind: AttentionKind.month,
    subject: 'invoicing',
    action: AttentionAction.issue,
    waitingSince: _now,
    count: 4,
  ),
  const Attention.unread('stockLow'),
]);

/// A person of a business with every feature on and every permission held,
/// the decision surface off when [surface] is false, with the app's sources
/// replaced by [sources] when given.
List<Override> _scope({bool surface = true, List<AttentionSource>? sources}) =>
    [
      for (final o in standardTestOverrides())
        // The helper wires the app's sources; a test that counts them puts
        // its own in their place, and a container takes one override per
        // provider.
        if (sources == null || !attentionFromFeatures.contains(o)) o,
      if (sources != null) attentionSourcesProvider.overrideWithValue(sources),
      enabledFeaturesSyncProvider.overrideWithValue({
        for (final f in WorkspaceFeature.values)
          if (surface || f != WorkspaceFeature.decisionSurface) f,
      }),
      myPermissionsProvider.overrideWithValue(
        WorkspacePermission.values.toSet(),
      ),
      testReadyWorkspaceContext(),
    ];

/// The sources the app registers, each counting how often its read is
/// called: a source's read is where its requests are made, so equal calls on
/// the same fixture are equal requests.
({List<AttentionSource> sources, int Function() calls}) _countedSources() {
  final container = ProviderContainer(overrides: standardTestOverrides());
  final registered = container.read(attentionSourcesProvider);
  container.dispose();
  var calls = 0;
  return (
    sources: [
      for (final s in registered)
        AttentionSource(
          id: s.id,
          feature: s.feature,
          permissions: s.permissions,
          reads: s.reads,
          lines: (ref) {
            calls++;
            return s.lines(ref);
          },
        ),
    ],
    calls: () => calls,
  );
}

/// [n] lines of work, each its own subject, so none is a double.
List<Attention> _work(int n) => [
  for (var i = 0; i < n; i++)
    Attention(
      kind: AttentionKind.work,
      subject: 'work-$i',
      action: AttentionAction.reorderStock,
      waitingSince: _now,
    ),
];

/// A container with one source, which answers [lines] and counts its reads.
({ProviderContainer container, int Function() reads}) _oneSource(
  List<Attention> Function() lines,
) {
  var reads = 0;
  final container = ProviderContainer(
    overrides: _scope(
      sources: [
        AttentionSource(
          id: 'work',
          lines: (ref) async {
            reads++;
            return lines();
          },
        ),
      ],
    ),
  );
  addTearDown(container.dispose);
  return (container: container, reads: () => reads);
}

/// Lets every pending read answer and every disposal run.
Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// A container of [_scope] with the counted sources, listening to
/// [watched] as a page would.
({ProviderContainer container, int Function() calls}) _counted(
  List<ProviderListenable<Object?>> watched,
) {
  final counted = _countedSources();
  final container = ProviderContainer(
    overrides: _scope(sources: counted.sources),
  );
  addTearDown(container.dispose);
  for (final w in watched) {
    final sub = container.listen(w, (_, _) {});
    addTearDown(sub.close);
  }
  return (container: container, calls: counted.calls);
}

/// The source reads a cold start makes when it watches [watched], once
/// everything has answered.
Future<int> _readsOfColdStart(List<ProviderListenable<Object?>> watched) async {
  final run = _counted(watched);
  await _settle();
  return run.calls();
}

/// What a save of the business does to the providers: the business and its
/// captured context are read again (the availability page, for one, saves on
/// each arrow key and invalidates the context).
void _saveTheBusiness(ProviderContainer container) => container
  ..invalidate(currentWorkspaceProvider)
  ..invalidate(workspaceContextProvider);

void main() {
  test('the menu count is the number of lines of work: a part not read is '
      'not counted', () async {
    final container = ProviderContainer(
      overrides: [
        ..._scope(),
        attentionProvider.overrideWith((ref) async => _lines),
      ],
    );
    addTearDown(container.dispose);
    final sub = container.listen(attentionMenuCountProvider, (_, _) {});
    addTearDown(sub.close);
    await _settle();
    expect(container.read(attentionMenuCountProvider), 3);
    expect(
      container.read(attentionMenuCountProvider),
      workLinesOf(_lines).length,
    );
  });

  test('with the decision surface off the count is none and the list is not '
      'read at all', () async {
    var built = 0;
    final container = ProviderContainer(
      overrides: [
        ..._scope(surface: false),
        attentionProvider.overrideWith((ref) async {
          built++;
          return _lines;
        }),
      ],
    );
    addTearDown(container.dispose);
    final sub = container.listen(attentionMenuCountProvider, (_, _) {});
    addTearDown(sub.close);
    await _settle();
    expect(container.read(attentionMenuCountProvider), 0);
    expect(built, 0, reason: 'a count nobody sees must cost no read');
  });

  test('alone, the count reads the list once and lets it go', () async {
    final run = _counted([attentionMenuCountProvider]);
    await _settle();
    expect(run.calls(), greaterThan(0), reason: 'the fixture reads sources');
    expect(
      run.container.exists(attentionProvider),
      isFalse,
      reason: 'no page keeps the list, so the count must not either',
    );
  });

  test('a save of the business off the attention pages reads no source; '
      'the list kept live would read them all again', () async {
    // Before: the list kept live on every page, as a count that watched it
    // did.
    final live = _counted([attentionProvider]);
    await _settle();
    final liveBefore = live.calls();
    _saveTheBusiness(live.container);
    await _settle();
    final liveReads = live.calls() - liveBefore;

    // After: the menu's own count, on a page that does not show the list.
    final menu = _counted([attentionMenuCountProvider]);
    await _settle();
    final menuBefore = menu.calls();
    final countBefore = menu.container.read(attentionMenuCountProvider);
    _saveTheBusiness(menu.container);
    await _settle();
    final menuReads = menu.calls() - menuBefore;

    expect(liveReads, greaterThan(0), reason: 'the save must reach the list');
    expect(menuReads, 0, reason: 'live list: $liveReads source reads');
    expect(menu.container.read(attentionMenuCountProvider), countBefore);
  });

  test('cost: a cold start with the menu count makes no more requests than a '
      'cold start that opens the Overview today', () async {
    // Today the Overview reads the list for its "Needs attention" block.
    final overview = await _readsOfColdStart([attentionProvider]);
    // The Overview with the menu beside it, as the desk draws them.
    final withMenu = await _readsOfColdStart([
      attentionProvider,
      attentionMenuCountProvider,
    ]);
    // The menu alone: a cold start that lands on another page.
    final menuOnly = await _readsOfColdStart([attentionMenuCountProvider]);
    expect(overview, greaterThan(0), reason: 'the fixture must read sources');
    expect(withMenu, overview);
    expect(menuOnly, lessThanOrEqualTo(overview));
  });

  test('while a page keeps the list live, the count takes its new answers '
      'without reading for itself', () async {
    var lines = _work(3);
    final run = _oneSource(() => lines);
    final container = run.container;
    final page = container.listen(attentionProvider, (_, _) {});
    addTearDown(page.close);
    final menu = container.listen(attentionMenuCountProvider, (_, _) {});
    addTearDown(menu.close);
    await _settle();
    expect(container.read(attentionMenuCountProvider), 3);
    expect(run.reads(), 1, reason: 'the page and the menu share one read');

    lines = _work(2);
    container.invalidate(attentionProvider); // the page's refresh
    await _settle();
    expect(container.read(attentionMenuCountProvider), 2);
    expect(run.reads(), 2);
  });

  test('invalidated, as a realtime change does, the count reads once more '
      'and keeps its last value until the answer', () async {
    var lines = _work(3);
    final run = _oneSource(() => lines);
    final container = run.container;
    final menu = container.listen(attentionMenuCountProvider, (_, _) {});
    addTearDown(menu.close);
    await _settle();
    expect(run.reads(), 1);

    lines = _work(6);
    container.invalidate(attentionMenuCountProvider);
    expect(container.read(attentionMenuCountProvider), 3, reason: 'kept');
    await _settle();
    expect(container.read(attentionMenuCountProvider), 6);
    expect(run.reads(), 2);
  });

  testWidgets('the work of the invoices is counted at Invoices, not at My '
      'finances', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    WorkspaceEvent waiting(String id, String member) => WorkspaceEvent(
      id: id,
      workspaceId: 'ws-1',
      type: EventType.invoiceWriteoff,
      action: EventAction.created,
      status: EventStatus.pending,
      actorMemberId: 'somebody',
      subjectMemberId: member,
      payload: const {},
      createdAt: _now,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(
            workspace: FakeWorkspaceRepository.withWorkspace(
              featureFlags: const {
                'workspaceOverview': true,
                'decisionSurface': true,
                'invoicing': true,
                'eventsTab': true,
              },
            ),
          ),
          webShellProvider.overrideWithValue(true),
          // A customer's invoice and the person's own, each with a decision.
          myPendingEventsProvider.overrideWith(
            (ref) async => [waiting('a', 'customer'), waiting('b', 'member-1')],
          ),
          attentionProvider.overrideWith(
            (ref) async => [
              ..._lines,
              const Attention(
                kind: AttentionKind.month,
                subject: 'keepOriginals',
                action: AttentionAction.invoicingTodo,
                route: '/invoices',
              ),
              const Attention(
                kind: AttentionKind.month,
                subject: 'issueDrafts',
                action: AttentionAction.invoicingTodo,
                route: '/invoices',
              ),
            ],
          ),
        ],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const PageStorageKey('drawer-group-sales-false')));
    await tester.pumpAndSettle();
    String? badgeAt(String key) {
      final entry = find.byKey(ValueKey(key));
      expect(entry, findsOneWidget);
      final badge = find.descendant(of: entry, matching: find.byType(Badge));
      return badge.evaluate().isEmpty
          ? null
          : (tester.widget<Badge>(badge).label! as Text).data;
    }

    expect(badgeAt('drawer-invoices'), '2');
    expect(
      badgeAt('drawer-tab-${ShellBranch.money}'),
      '1',
      reason: 'only the decision on the person\'s own invoice',
    );
  });

  testWidgets('the menu entry carries the count its page says', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(
            workspace: FakeWorkspaceRepository.withWorkspace(
              featureFlags: const {
                'workspaceOverview': true,
                'decisionSurface': true,
              },
            ),
          ),
          webShellProvider.overrideWithValue(true),
          attentionProvider.overrideWith((ref) async => _lines),
        ],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    final entry = find.byKey(const ValueKey('drawer-attention'));
    expect(entry, findsOneWidget);
    final badge = tester.widget<Badge>(
      find.descendant(of: entry, matching: find.byType(Badge)),
    );
    expect((badge.label! as Text).data, '3');

    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(AttentionSections.summaryKey)).data,
      '3 things wait for you',
      reason: 'the menu and the page count the same lines',
    );
  });
}
