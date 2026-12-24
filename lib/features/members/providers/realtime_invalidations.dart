// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2495 — what the member directory caches, by table. Composed in
// lib/app/realtime_invalidations.dart.
import '../../../core/realtime/invalidation_registry.dart';
import 'client_record_disposal_providers.dart';
import 'client_record_hold_providers.dart';
import 'client_record_providers.dart';
import 'directory_providers.dart';
import 'employment_providers.dart';

final membersInvalidations = [
  InvalidationContribution(
    const ['reservations'],
    [directoryReservationsProvider],
  ),
  // a disposal changes or removes the records, in the lists of their clients as well
  InvalidationContribution(
    const ['client_records'],
    [clientRecordDisposalPreviewProvider, clientRecordsOfProvider, clientRecordProvider, clientRecordHoldsProvider],
  ),
  // a hold placed or released changes which records may go
  InvalidationContribution(
    const ['client_record_holds'],
    [clientRecordDisposalPreviewProvider, clientRecordHoldsProvider],
  ),
  InvalidationContribution(
    const ['employment_terms', 'employee_bank_revisions'],
    [employmentOfProvider, employeesProvider],
  ),
];
