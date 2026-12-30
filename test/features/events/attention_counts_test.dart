// SPDX-License-Identifier: AGPL-3.0-or-later
// Invariant: alert counts belong to one person, server and workspace;
// reading new updates preserves pending decisions and the visible feed.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/core/backend/backend_settings.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/events/domain/notification_feed.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/attention_providers.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/workspace/domain/member_note.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mock_providers.dart';

class _Clock implements Clock {
  _Clock(this.at);
  DateTime at;
  @override
  DateTime now() => at;
}

void main() {
  final before = DateTime.utc(2026, 10, 8, 8);
  final now = DateTime.utc(2026, 10, 8, 9);
  WorkspaceEvent event(String id, {String workspace = 'ws-1', EventType type = EventType.invoiceIssue,
      EventStatus status = EventStatus.applied}) =>
      WorkspaceEvent(id: id, workspaceId: workspace, type: type,
        action: EventAction.created, status: status,
        actorMemberId: 'other', subjectMemberId: 'member-1',
        payload: const {}, createdAt: now);
  MemberNote note(String id, {String? to}) => MemberNote(id: id, workspaceId: 'ws-1',
      fromMemberId: 'other', toMemberId: to, body: 'Update', createdAt: now);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('reading Finance preserves other categories and the visit unread rows', () async {
    final clock = _Clock(before);
    final c = ProviderContainer(overrides: [clockProvider.overrideWithValue(clock), realClockProvider.overrideWithValue(clock)]);
    addTearDown(c.dispose);
    await c.read(updatesSeenProvider('filtered').future);
    clock.at = now;
    await c.read(updatesSeenProvider('filtered').notifier)
        .markOpened(categories: {NotificationCategory.money});
    final read = c.read(updatesSeenProvider('filtered')).requireValue;
    expect(read.seenFor(NotificationCategory.money), now);
    expect(read.seenFor(NotificationCategory.reservations), before);
    expect(read.visitFor(NotificationCategory.money), before);
    await c.read(updatesSeenProvider('filtered').notifier)
        .markOpened(categories: {NotificationCategory.reservations}, newVisit: false);
    expect(c.read(updatesSeenProvider('filtered')).requireValue.visitFor(NotificationCategory.money), before);
    final reloaded = ProviderContainer(overrides: [clockProvider.overrideWithValue(clock), realClockProvider.overrideWithValue(clock)]);
    addTearDown(reloaded.dispose);
    final persisted = await reloaded.read(updatesSeenProvider('filtered').future);
    expect(persisted.seenFor(NotificationCategory.money), now);
    expect(persisted.seenFor(NotificationCategory.members), before);
  });

  test('a first visit establishes a baseline; a later visit keeps its new feed rows', () async {
    final clock = _Clock(before);
    final c = ProviderContainer(overrides: [clockProvider.overrideWithValue(clock), realClockProvider.overrideWithValue(clock)]);
    addTearDown(c.dispose);
    expect((await c.read(updatesSeenProvider('person-server-space').future)).seenUntil, before);
    clock.at = now;
    await c.read(updatesSeenProvider('person-server-space').notifier).markOpened();
    final opened = c.read(updatesSeenProvider('person-server-space')).requireValue;
    expect(opened.seenUntil, now);
    expect(opened.visitCutoff, before);
    final reloaded = ProviderContainer(overrides: [clockProvider.overrideWithValue(clock), realClockProvider.overrideWithValue(clock)]);
    addTearDown(reloaded.dispose);
    expect((await reloaded.read(updatesSeenProvider('person-server-space').future)).seenUntil, now);
    expect((await reloaded.read(updatesSeenProvider('another-person').future)).seenUntil, now);
  });

  test('the acknowledgement identity follows account, server and workspace', () async {
    final c = ProviderContainer(overrides: standardTestOverrides());
    addTearDown(c.dispose);
    final subscription = c.listen(attentionScopeProvider, (_, _) {});
    addTearDown(subscription.close);
    await c.read(activeWorkspaceIdProvider.future);
    final server = await c.read(activeBackendProvider.future);
    await c.pump();
    expect(c.read(attentionScopeProvider), jsonEncode([server.url, c.read(currentAccountIdProvider), 'ws-1']));
    c.read(activeWorkspaceIdProvider.notifier).activate('ws-2');
    await c.pump();
    expect(c.read(attentionScopeProvider), jsonEncode([server.url, c.read(currentAccountIdProvider), 'ws-2']));
  });

  test('new invoices and reminders count once; pending decisions survive reading', () async {
    SharedPreferences.setMockInitialValues({'workspace_updates_seen_scope': before.toIso8601String()});
    final pending = event('decision', type: EventType.payment);
    final c = ProviderContainer(overrides: [
      ...standardTestOverrides(clock: FixedClock(now), updateSeenStore: PrefsUpdateSeenStore.new),
      attentionScopeProvider.overrideWithValue('scope'),
      eventsProvider.overrideWith((ref) async => [event('invoice'), event('reminder', type: EventType.invoiceReminder), pending, event('foreign', workspace: 'ws-2')]),
      myPendingEventsProvider.overrideWith((ref) async => [pending]),
      myNotesProvider.overrideWith((ref) async => [note('broadcast'), note('direct', to: 'member-1')]),
      unreadNoteIdsProvider.overrideWith((ref) async => {'broadcast', 'direct'}),
    ]);
    addTearDown(c.dispose);
    final subscription = c.listen(workspaceAttentionProvider, (_, _) {});
    addTearDown(subscription.close);
    await c.read(activeWorkspaceIdProvider.future);
    await c.pump();
    await Future.wait([c.read(eventsProvider.future),
      c.read(myPendingEventsProvider.future), c.read(myNotesProvider.future),
      c.read(unreadNoteIdsProvider.future), c.read(updatesSeenProvider('scope').future)]);
    await c.pump();
    expect(c.read(workspaceAttentionProvider), (total: 4, updates: 3, pending: 1, money: 3));
    await c.read(updatesSeenProvider('scope').notifier).markOpened();
    await c.pump();
    expect(c.read(workspaceAttentionProvider), (total: 2, updates: 1, pending: 1, money: 1));
    c.read(activeWorkspaceIdProvider.notifier).activate('ws-2');
    await c.pump();
    expect(c.read(workspaceAttentionProvider).pending, 0);
  });

  test('disabled broadcasts never fetch or count their messages', () async {
    var fetched = false;
    final c = ProviderContainer(overrides: [
      ...standardTestOverrides(),
      attentionScopeProvider.overrideWithValue('broadcasts-off'),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.eventsTab}),
      myNotesProvider.overrideWith((ref) async { fetched = true; return [note('broadcast')]; }),
    ]);
    addTearDown(c.dispose);
    final subscription = c.listen(workspaceAttentionProvider, (_, _) {});
    addTearDown(subscription.close);
    await c.read(activeWorkspaceIdProvider.future);
    await c.pump();
    expect(c.read(workspaceAttentionProvider).total, 0);
    expect(fetched, isFalse);
  });

  test('disabled Alerts has no badge and never requests its feed', () async {
    final c = ProviderContainer(overrides: [
      enabledFeaturesSyncProvider.overrideWithValue(const <WorkspaceFeature>{}),
      eventsProvider.overrideWith((ref) => throw StateError('must not fetch')),
    ]);
    addTearDown(c.dispose);
    expect(c.read(workspaceAttentionProvider), (total: 0, updates: 0, pending: 0, money: 0));
  });

  test('loading and failed updates never invent a Finance count', () async {
    final response = Completer<List<WorkspaceEvent>>();
    final c = ProviderContainer(overrides: [
      ...standardTestOverrides(), attentionScopeProvider.overrideWithValue('loading'),
      eventsProvider.overrideWith((ref) => response.future),
    ]);
    addTearDown(c.dispose);
    final subscription = c.listen(workspaceAttentionProvider, (_, _) {});
    addTearDown(subscription.close);
    await c.read(activeWorkspaceIdProvider.future);
    await c.pump();
    expect(c.read(workspaceAttentionProvider).money, 0);
    final failed = expectLater(c.read(eventsProvider.future), throwsStateError);
    response.completeError(StateError('offline'));
    await failed;
    await c.pump();
    expect(c.read(workspaceAttentionProvider).money, 0);
  });

  group('#5193 the app icon shows the inbox number', () {
    late List<WorkspaceEvent> feed, decisions;
    late FakeAppBadge badge;
    StateError? failure;
    Future<ProviderContainer> start() async {
      SharedPreferences.setMockInitialValues({'workspace_updates_seen_icon': before.toIso8601String()});
      badge = FakeAppBadge();
      final c = ProviderContainer(overrides: [
        ...standardTestOverrides(clock: FixedClock(now), badge: badge, updateSeenStore: PrefsUpdateSeenStore.new),
        attentionScopeProvider.overrideWithValue('icon'),
        eventsProvider.overrideWith((ref) async => failure == null ? feed : throw failure!),
        myPendingEventsProvider.overrideWith((ref) async => decisions),
        myNotesProvider.overrideWith((ref) async => const []),
        unreadNoteIdsProvider.overrideWith((ref) async => const <String>{}),
      ]);
      addTearDown(c.dispose);
      final subscription = c.listen(appBadgeSyncProvider, (_, _) {});
      addTearDown(subscription.close);
      await c.read(activeWorkspaceIdProvider.future);
      await settle(c);
      return c;
    }

    setUp(() {
      final a = event('decision-a', type: EventType.reservation, status: EventStatus.pending);
      final b = event('decision-b', type: EventType.reservation, status: EventStatus.pending);
      decisions = [a, b];
      feed = [a, b, event('booking', type: EventType.reservation), event('invoice')];
      failure = null;
    });

    test('two decisions and two unseen updates are 4 on both; reading and deciding clear them', () async {
      final c = await start();
      expect(c.read(workspaceAttentionProvider).total, 4);
      expect(badge.counts.last, 4, reason: 'the inbox number, not decisions + messages');
      await c.read(updatesSeenProvider('icon').notifier).markOpened(categories: {NotificationCategory.reservations});
      await settle(c);
      expect((c.read(workspaceAttentionProvider).total, badge.counts.last), (3, 3));
      await c.read(updatesSeenProvider('icon').notifier).markOpened(categories: {NotificationCategory.money});
      await settle(c);
      expect((c.read(workspaceAttentionProvider).total, badge.counts.last), (2, 2));
      decisions = [];
      c.invalidate(myPendingEventsProvider);
      await settle(c);
      expect((c.read(workspaceAttentionProvider).total, badge.counts.last), (0, 0), reason: 'cleared at zero');
    });

    test('a failed read writes nothing and says so; the next good read writes the number', () async {
      failure = StateError('offline');
      final c = await start();
      expect(c.read(appBadgeCountProvider), isA<AsyncError<int>>(), reason: 'unreadable, not 0');
      expect(badge.counts, isEmpty, reason: 'the icon keeps its last number');
      failure = null;
      c.invalidate(eventsProvider);
      await settle(c);
      expect(c.read(appBadgeCountProvider), const AsyncData(4));
      expect(badge.counts, [4]);
    });

    test('nothing is written while a source is still loading', () async {
      final pending = Completer<List<WorkspaceEvent>>();
      badge = FakeAppBadge();
      final c = ProviderContainer(overrides: [
        ...standardTestOverrides(clock: FixedClock(now), badge: badge),
        attentionScopeProvider.overrideWithValue('icon'),
        eventsProvider.overrideWith((ref) async => feed),
        myPendingEventsProvider.overrideWith((ref) => pending.future),
      ]);
      addTearDown(c.dispose);
      final subscription = c.listen(appBadgeSyncProvider, (_, _) {});
      addTearDown(subscription.close);
      await settle(c);
      expect(c.read(appBadgeCountProvider), isA<AsyncLoading<int>>());
      expect(badge.counts, isEmpty);
      pending.complete(decisions);
      await settle(c);
      expect(badge.counts.last, 2);
    });
  });
}

/// Lets every overridden future land and the derived counts follow.
Future<void> settle(ProviderContainer c) async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
    await c.pump();
  }
}
