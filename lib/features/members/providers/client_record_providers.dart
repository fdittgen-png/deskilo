// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4182 (CR1) -- the client records of the selected business: the door, the commands and the reads. A read that
// failed stays an error the screen words with its retry; it is never read as "no record". Every read is recorded on
// the server, so nothing here retries on its own.
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../application/client_record_commands.dart';
import '../domain/client_consent.dart';
import '../domain/client_record.dart';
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

/// A read is recorded each time it is made: never repeated behind the person's back.
Duration? _noRetry(int retryCount, Object error) => null;
