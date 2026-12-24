// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What keeps the client records of the selected business: the door, the commands, the holds in place a page at a time, and
// the policies a record can be put under. A read that failed stays an error with its retry; it is never "no hold".
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/trace/trace_logger.dart';
import '../application/client_record_hold_commands.dart';
import '../domain/client_record_holds.dart';

part 'client_record_hold_providers.g.dart';

/// The door to the holds: the app wires the live one on the selected business's client, the Demo its own.
@riverpod
ClientRecordHoldsRepository clientRecordHoldsRepository(Ref ref) =>
    throw UnimplementedError('the holds on client records are wired by the app');

/// Placing and releasing holds, and naming the policy of a record.
@riverpod
ClientRecordHoldCommands clientRecordHoldCommands(Ref ref) =>
    ClientRecordHoldCommands(ref.watch(clientRecordHoldsRepositoryProvider));

/// The policies a record can be put under now, read when a person is about to name one.
@Riverpod(retry: _noRetry)
Future<List<NamablePolicy>> clientRecordPolicies(Ref ref, String workspaceId) =>
    ref.watch(clientRecordHoldsRepositoryProvider).policies(workspaceId);

/// The holds shown so far: the pages read, the key of the next one, and what became of asking for it.
class ClientRecordHoldsShown {
  const ClientRecordHoldsShown({required this.items, required this.next, this.readingMore = false, this.moreError});

  final List<ClientRecordHold> items;

  /// The key of the next page as the server gave it; null when all is shown.
  final Object? next;

  /// Whether the next page is being read.
  final bool readingMore;

  /// Why the next page did not come: the holds shown stay, and the page is asked for again by the same key.
  final Object? moreError;

  /// The hold on the whole business, which the first page has when there is one.
  ClientRecordHold? get ofBusiness => items.where((h) => h.scope == HoldScope.business).firstOrNull;

  /// The hold on the record [recordId] alone, when it was read already.
  ClientRecordHold? of(String recordId) => items.where((h) => h.record?.recordId == recordId).firstOrNull;
}

/// The holds in place in one business, a page at a time.
@Riverpod(retry: _noRetry)
class ClientRecordHolds extends _$ClientRecordHolds {
  @override
  Future<ClientRecordHoldsShown> build(String workspaceId) async {
    // who placed a hold comes with the list and has no id to go by: their name is replaced here while filming
    final filming = ref.watch(recordingPrivacyProvider);
    final page = await ref.watch(clientRecordHoldsRepositoryProvider).holds(workspaceId);
    return ClientRecordHoldsShown(items: _named(page.items, filming: filming), next: page.next);
  }

  /// Reads the next page and adds it; a second call while one is under way asks nothing.
  Future<void> more() async {
    final shown = state.value;
    if (shown == null || shown.next == null || shown.readingMore) return;
    final filming = ref.read(recordingPrivacyProvider);
    final reading = ClientRecordHoldsShown(items: shown.items, next: shown.next, readingMore: true);
    state = AsyncData(reading);
    ClientRecordHoldsShown now;
    try {
      final page = await ref.read(clientRecordHoldsRepositoryProvider).holds(workspaceId, after: shown.next);
      now = ClientRecordHoldsShown(items: [...shown.items, ..._named(page.items, filming: filming)], next: page.next);
    } on Object catch (e, st) {
      TraceLogger.instance.error('members', 'more holds on client records not read', error: e, stackTrace: st);
      now = ClientRecordHoldsShown(items: shown.items, next: shown.next, moreError: e);
    }
    // the list was read anew meanwhile, after a hold was placed or released: the page belongs to the one before
    if (!ref.mounted || !identical(state.value, reading)) return;
    state = AsyncData(now);
  }

  /// [items] with invented names for who placed them while the app is filmed; the client's name is replaced where it is
  /// shown, by the client's id.
  static List<ClientRecordHold> _named(List<ClientRecordHold> items, {required bool filming}) => [
    for (final h in items)
      if (filming && h.placedByName.isNotEmpty)
        ClientRecordHold(
          id: h.id,
          scope: h.scope,
          placedByName: recordingName(h.placedByName, h.placedByName),
          placedAt: h.placedAt,
          reason: h.reason,
          record: h.record,
        )
      else
        h,
  ];
}

/// A failed read waits for the person, who sees it with its retry.
Duration? _noRetry(int retryCount, Object error) => null;
