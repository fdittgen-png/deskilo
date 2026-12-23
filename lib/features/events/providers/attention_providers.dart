// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:convert';

import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/backend/backend_settings.dart';
import '../../../core/badge/app_badge.dart';
import '../../../core/storage/prefs_stores.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/notification_feed.dart';
import '../domain/workspace_event.dart';
import 'event_providers.dart';

part 'attention_providers.g.dart';

abstract class UpdateSeenStore {
  Future<String?> read();
  Future<void> write(String? value);
}

@visibleForTesting
class PrefsUpdateSeenStore extends PrefsStringStore implements UpdateSeenStore {
  const PrefsUpdateSeenStore(super.key);
}

@Riverpod(keepAlive: true)
UpdateSeenStore updateSeenStore(Ref ref, String key) => PrefsUpdateSeenStore(key);

/// A device acknowledgement belongs to one person, server and workspace.
@riverpod
String? attentionScope(Ref ref) {
  final account = ref.watch(currentAccountIdProvider);
  final workspace = ref.watch(activeWorkspaceIdProvider).value;
  final server = ref.watch(activeBackendProvider).value?.url;
  return account == null || workspace == null || server == null
      ? null : jsonEncode([server, account, workspace]);
}

class UpdateReadState {
  const UpdateReadState(this.seenUntil, this.visitCutoff,
      {this.categories = const {}, this.visitCategories = const {}});
  final DateTime seenUntil;
  final DateTime visitCutoff;
  final Map<NotificationCategory, DateTime> categories, visitCategories;
  DateTime seenFor(NotificationCategory category) => _later(seenUntil, categories[category]);
  DateTime visitFor(NotificationCategory category) => _later(visitCutoff, visitCategories[category]);
  static DateTime _later(DateTime baseline, DateTime? value) =>
      value != null && value.isAfter(baseline) ? value : baseline;
}

/// Badges clear immediately; the currently visible feed retains its new rows.
@Riverpod(keepAlive: true)
class UpdatesSeen extends _$UpdatesSeen {
  @override
  Future<UpdateReadState> build(String scope) async {
    final now = ref.watch(clockProvider).now();
    final store = ref.read(updateSeenStoreProvider('workspace_updates_seen_$scope'));
    final stored = DateTime.tryParse(await store.read() ?? '');
    final cutoff = stored ?? now;
    if (stored == null) await store.write(cutoff.toUtc().toIso8601String());
    final categories = <NotificationCategory, DateTime>{};
    for (final category in NotificationCategory.values) {
      final value = DateTime.tryParse(await _categoryStore(category).read() ?? '');
      if (value != null) categories[category] = value;
    }
    return UpdateReadState(cutoff, cutoff, categories: categories, visitCategories: categories);
  }

  UpdateSeenStore _categoryStore(NotificationCategory category) =>
      ref.read(updateSeenStoreProvider('workspace_updates_seen_${scope}_${category.wire}'));

  Future<void> markOpened({Set<NotificationCategory> categories = const {},
      bool newVisit = true}) async {
    try {
      final loaded = await future;
      if (!ref.mounted) return;
      final previous = state.value ?? loaded;
      final now = ref.read(clockProvider).now();
      state = AsyncData(UpdateReadState(categories.isEmpty ? now : previous.seenUntil,
        newVisit ? previous.seenUntil : previous.visitCutoff,
        categories: {...previous.categories, for (final category in categories) category: now},
        visitCategories: newVisit ? previous.categories : previous.visitCategories));
      if (categories.isEmpty) {
        await ref.read(updateSeenStoreProvider('workspace_updates_seen_$scope')).write(now.toUtc().toIso8601String());
      } else {
        for (final category in categories) {
          await _categoryStore(category).write(now.toUtc().toIso8601String());
        }
      }
    } on Object catch (e, st) {
      TraceLogger.instance.warn('events', 'update acknowledgement unavailable',
          error: e, stackTrace: st);
    }
  }
}

typedef AttentionCounts = ({int total, int updates, int pending, int money});

/// The inbox's counts and whether every source they read was readable.
/// [failure] is the first source that failed; [loading] says one has not
/// arrived yet. Both leave [counts] partial, so no reader may take its
/// total as the truth.
typedef AttentionReading = ({
  AttentionCounts counts, bool loading, (Object, StackTrace)? failure,
});

const AttentionCounts _none = (total: 0, updates: 0, pending: 0, money: 0);

/// Reads the sources of a count and remembers whether one of them was still
/// arriving or failed, so the count can say it is partial.
class _Sources {
  bool loading = false;
  (Object, StackTrace)? failure;

  T? read<T>(AsyncValue<T> value) {
    if (value.hasError) {
      failure ??= (value.error!, value.stackTrace ?? StackTrace.current);
      return null;
    }
    if (value.isReloading || !value.hasValue) loading = true;
    return value.isReloading ? null : value.value;
  }

  AttentionReading reading(AttentionCounts counts) =>
      (counts: counts, loading: loading && failure == null, failure: failure);
}

/// #5193 — the one computation of what waits for me in the active space.
/// The inbox, the app icon and the active space's tile all read it.
/// It uses the same authorized feed and pending-decision list as Alerts.
/// An unread pending event counts once, and direct messages stay in Messages.
@riverpod
AttentionReading attentionReading(Ref ref) => _readAttention(ref, duringVisit: false);

/// Reads the sources and counts them. [duringVisit] measures "new" from before the visit to the Alerts that is going on,
/// as their rows do, instead of from this moment.
AttentionReading _readAttention(Ref ref, {required bool duringVisit}) {
  final sources = _Sources();
  final features = ref.watch(enabledFeaturesSyncProvider);
  if (!features.contains(WorkspaceFeature.eventsTab)) return sources.reading(_none);
  final scope = ref.watch(attentionScopeProvider);
  final active = ref.watch(activeWorkspaceIdProvider);
  final workspace = sources.read(active);
  if (scope == null || workspace == null) {
    // Signed out, or no space at all: nothing waits. Otherwise the person,
    // the server or the space is still arriving.
    final settled = ref.watch(currentAccountIdProvider) == null ||
        (active.hasValue && !active.isReloading && workspace == null);
    sources.loading = !settled;
    return sources.reading(_none);
  }
  final messages = features.contains(WorkspaceFeature.memberNotifications);
  final unread = (messages ? sources.read(ref.watch(unreadNoteIdsProvider)) : null) ?? const {};
  final notes = (messages ? sources.read(ref.watch(myNotesProvider)) : null) ?? const [];
  return sources.reading(_countsIn(workspace,
    elsewhere: _onInvoices(ref, features),
    seenFor: switch (sources.read(ref.watch(updatesSeenProvider(scope)))) {
      final state? => duringVisit ? state.visitFor : state.seenFor,
      null => null,
    },
    events: sources.read(ref.watch(eventsProvider)) ?? const [],
    pending: sources.read(ref.watch(myPendingEventsProvider)) ?? const [],
    broadcasts: {for (final n in notes)
      if (n.workspaceId == workspace && n.isBroadcast && unread.contains(n.id)) n.id}));
}

/// The events about an invoice, whose work is done on the invoicing pages.
const _invoiceEvents = {EventType.invoicePayment, EventType.invoicePaymentReversed, EventType.invoiceWriteoff,
  EventType.invoiceReminder, EventType.invoiceIssued, EventType.invoiceIssue, EventType.invoiceVoid, EventType.refund};

/// Tells the events a person finds under Invoices instead of My finances: the ones about somebody else's invoice, for
/// whoever has the invoicing pages. What is about their own invoice stays at My finances, as everything does for the rest.
bool Function(WorkspaceEvent) _onInvoices(Ref ref, Set<WorkspaceFeature> features) {
  final invoices = features.contains(WorkspaceFeature.invoicing) &&
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.issueInvoices);
  final me = ref.watch(myMemberProvider).value?.id;
  return (e) => invoices && _invoiceEvents.contains(e.type) && e.subjectMemberId != me;
}

/// Counts what waits in [workspace]; [seenFor] says until when a category was read, null while that is not known.
/// [elsewhere] names the money events that are not found on My finances: they count in the total alone.
AttentionCounts _countsIn(String workspace, {required bool Function(WorkspaceEvent) elsewhere,
    required DateTime Function(NotificationCategory)? seenFor,
    required List<WorkspaceEvent> events, required List<WorkspaceEvent> pending,
    required Set<String> broadcasts}) {
  final pendingIds = {for (final e in pending) if (e.workspaceId == workspace) e.id};
  final newEvents = seenFor == null ? const <WorkspaceEvent>[] : [
    for (final e in events)
      if (e.workspaceId == workspace && e.createdAt.isAfter(seenFor(categoryOfEvent(e)))) e];
  final updates = {for (final e in newEvents) if (!pendingIds.contains(e.id)) e.id};
  final money = {for (final e in [...newEvents, ...pending])
    if (e.workspaceId == workspace && categoryOfEvent(e) == NotificationCategory.money && !elsewhere(e)) e.id};
  return (total: pendingIds.length + updates.length + broadcasts.length,
    updates: updates.length + broadcasts.length, pending: pendingIds.length,
    money: money.length);
}

/// What the inbox shows: a source that is loading or failed counts as empty.
@riverpod
AttentionCounts workspaceAttention(Ref ref) => ref.watch(attentionReadingProvider).counts;

/// Whether the Alerts are on the screen now. The page says so itself.
@Riverpod(keepAlive: true)
class AlertsOnScreen extends _$AlertsOnScreen {
  @override
  bool build() => false;

  /// Called by the page when it comes and when it goes.
  void show({required bool showing}) {
    if (ref.mounted && state != showing) state = showing;
  }
}

/// The counts the shell and the Alerts page both write down. Opening the page marks its rows as read at once, for the app
/// icon and the next visit; while the page stands there its rows still read as new, so the shell counts them too.
@riverpod
AttentionCounts shownAttention(Ref ref) => ref.watch(alertsOnScreenProvider)
    ? _readAttention(ref, duringVisit: true).counts
    : ref.watch(workspaceAttentionProvider);

/// #5193 — the app icon's number: the inbox's total, but only once every
/// source it reads was read. A loading source is [AsyncLoading], a failed
/// one [AsyncError]: neither is a number to write on the icon.
@riverpod
AsyncValue<int> appBadgeCount(Ref ref) {
  final reading = ref.watch(attentionReadingProvider);
  final failure = reading.failure;
  if (failure != null) return AsyncError(failure.$1, failure.$2);
  if (reading.loading) return const AsyncLoading();
  return AsyncData(reading.counts.total);
}

/// #5193 — the one writer of the app icon's number. A count that cannot be
/// read leaves the icon as it was and is traced; it is never written as 0.
@riverpod
void appBadgeSync(Ref ref) {
  ref.listen(appBadgeCountProvider, (_, next) {
    switch (next) {
      case AsyncData(:final value):
        unawaited(ref.read(appBadgeProvider).update(value));
      case AsyncError(:final error, :final stackTrace):
        TraceLogger.instance.warn('events',
            'app icon count unavailable; the icon keeps its last number',
            error: error, stackTrace: stackTrace);
      case AsyncLoading():
        break;
    }
  }, fireImmediately: true);
}
