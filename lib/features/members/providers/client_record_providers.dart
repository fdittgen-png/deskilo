// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4182 (CR1) -- the client records of the selected business: the door, the commands and the reads. A read that
// failed stays an error the screen words with its retry; it is never read as "no record". Every read is recorded on
// the server, so nothing here retries on its own.
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/trace/trace_logger.dart';
import '../application/client_record_commands.dart';
import '../domain/client_consent.dart';
import '../domain/client_record.dart';
import '../domain/client_record_reads.dart';
import '../domain/client_record_repository.dart';

part 'client_record_providers.g.dart';

/// The door to the selected business's client records: the app wires the live one (`clientRecordsFromApp`), on the
/// selected business's client; the tests replace it.
@riverpod
ClientRecordRepository clientRecordRepository(Ref ref) =>
    throw UnimplementedError('the client records are wired by the app');

/// Writing notes and recording consents, behind the form's own checks.
@riverpod
ClientRecordCommands clientRecordCommands(Ref ref) => ClientRecordCommands(ref.watch(clientRecordRepositoryProvider));

/// The records of one customer (key: the business, the customer) the reader may open.
@Riverpod(retry: _noRetry)
Future<List<ClientRecordSummary>> clientRecordsOf(Ref ref, String workspaceId, String memberId) =>
    ref.watch(clientRecordRepositoryProvider).recordsOf(workspaceId, memberId);

/// One record with the notes the reader may read.
@Riverpod(retry: _noRetry)
Future<ClientRecord> clientRecord(Ref ref, String workspaceId, String recordId) =>
    ref.watch(clientRecordRepositoryProvider).read(workspaceId, recordId);

/// Every version of one customer's consents.
@Riverpod(retry: _noRetry)
Future<List<ClientConsent>> clientConsentsOf(Ref ref, String workspaceId, String memberId) =>
    ref.watch(clientRecordRepositoryProvider).consentsOf(workspaceId, memberId);

/// The names of the business's people as the app shows them to this person, for the client of a read: wired by the app,
/// empty without it, so that a client is then named by a neutral word.
@riverpod
AsyncValue<Map<String, String>> clientRecordNames(Ref ref) => const AsyncData({});

/// The reads shown so far: the pages read, the key of the next one, and what became of asking for it.
class ClientRecordReadsShown {
  const ClientRecordReadsShown({required this.items, required this.next, this.readingMore = false, this.moreError});

  final List<ClientRecordRead> items;

  /// The key of the next page as the server gave it; null when all is shown.
  final Object? next;

  /// Whether the next page is being read.
  final bool readingMore;

  /// Why the next page did not come: the reads shown stay, and the page is asked for again by the same key.
  final Object? moreError;
}

/// Who read the record of a client, or what a reader read: asked when the person opens the list, a page at a time.
@Riverpod(retry: _noRetry)
class ClientRecordReads extends _$ClientRecordReads {
  @override
  Future<ClientRecordReadsShown> build(String workspaceId, ClientRecordReadsBy by, String id) async {
    // the names of the readers come with the list and not from the members, so they are replaced here while filming
    final filming = ref.watch(recordingPrivacyProvider);
    final page = await ref.watch(clientRecordRepositoryProvider).reads(workspaceId, by, id);
    return ClientRecordReadsShown(items: _named(page.items, filming: filming), next: page.next);
  }

  /// Reads the next page and adds it; a second call while one is under way asks nothing.
  Future<void> more() async {
    final shown = state.value;
    if (shown == null || shown.next == null || shown.readingMore) return;
    final filming = ref.read(recordingPrivacyProvider);
    state = AsyncData(ClientRecordReadsShown(items: shown.items, next: shown.next, readingMore: true));
    try {
      final page = await ref.read(clientRecordRepositoryProvider).reads(workspaceId, by, id, after: shown.next);
      if (!ref.mounted) return;
      state = AsyncData(ClientRecordReadsShown(
        items: [...shown.items, ..._named(page.items, filming: filming)],
        next: page.next,
      ));
    } on Object catch (e, st) {
      TraceLogger.instance.error('members', 'more reads of client records not read', error: e, stackTrace: st);
      if (!ref.mounted) return;
      state = AsyncData(ClientRecordReadsShown(items: shown.items, next: shown.next, moreError: e));
    }
  }

  /// [items] with invented names for their readers while the app is filmed.
  static List<ClientRecordRead> _named(List<ClientRecordRead> items, {required bool filming}) => [
    for (final i in items)
      if (filming && i.readerName != null)
        i.withReaderName(recordingName(i.readerMemberId, i.readerName!))
      else
        i,
  ];
}

/// A read is recorded each time it is made: never repeated behind the person's back.
Duration? _noRetry(int retryCount, Object error) => null;
