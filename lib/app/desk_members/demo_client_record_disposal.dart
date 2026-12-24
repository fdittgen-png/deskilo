// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The disposal of the Demo's client records and the holds on them: both over the very records a client's tab shows, under
// the policies of the practice, with one hold its owner placed some weeks ago. Kept for as long as the Demo is open.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../core/demo/demo_persona.dart';
import '../../core/demo/demo_space_ids.dart';
import '../../core/time/clock.dart';
import '../../features/members/data/in_memory_client_record_disposal.dart';
import '../../features/members/data/in_memory_client_record_holds.dart';
import '../../features/members/data/in_memory_client_record_keeper.dart';
import '../../features/members/data/in_memory_client_records.dart';
import '../../features/members/domain/client_record.dart';
import '../../features/members/domain/client_record_disposal.dart';
import '../../features/members/providers/client_record_disposal_providers.dart';
import '../../features/members/providers/client_record_hold_providers.dart';
import '../../features/members/providers/client_record_providers.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'demo_client_records.dart' show demoPolicyOfRecords, demoPolicyOfSensitive;

/// How long the Demo's hold has stood when the Demo is opened.
const _heldFor = Duration(days: 45);

/// The terms of the practice's policies, in force since before its first record; how long each keeps a record is the
/// Demo's invention.
final _policies = [
  DisposalPolicy(id: demoPolicyOfRecords, name: 'Advice notes', version: 1, effectiveFrom: DateTime(2020), periodMonths: 24),
  DisposalPolicy(
    id: demoPolicyOfSensitive,
    name: 'Personal arrangements',
    category: ClientRecordCategory.sensitive,
    version: 1,
    effectiveFrom: DateTime(2020),
    periodMonths: 12,
    fromLastContact: true,
    action: DisposalAction.erase,
  ),
];

/// Who the client [memberId] of the practice is; null for anybody else. The Demo's cast is handed in by whoever starts it.
typedef DemoClientNames = String? Function(String memberId);

/// The Demo's records as its disposal and its holds ask for them.
InMemoryClientRecordKeeper _keeper(Ref ref, DemoClientNames nameOf) => InMemoryClientRecordKeeper(
  ref.watch(clientRecordRepositoryProvider) as InMemoryClientRecords,
  policies: (space) => space == demoPracticeSpaceId ? _policies : const [],
  nameOf: nameOf,
);

/// Whether the visitor administers the client records at this moment.
bool _administers(Ref ref) =>
    ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.clientRecords) &&
    ref.read(myPermissionsProvider).contains(WorkspacePermission.administerClientRecords);

/// The Demo's holds, over its own records; its owner placed the first one some weeks ago.
Override clientRecordHoldsFromDemo(DemoClientNames nameOf) => clientRecordHoldsRepositoryProvider.overrideWith((ref) {
  ref.keepAlive();
  final clock = ref.read(clockProvider);
  var seeding = true;
  final store = InMemoryClientRecordHolds(
    records: _keeper(ref, nameOf),
    now: () => seeding ? clock.now().subtract(_heldFor) : clock.now(),
    timezoneOf: (_) => ref.read(currentWorkspaceProvider).value?.timezone,
    writer: () => seeding ? DemoPersona.owner.memberId : ref.read(myMemberProvider).value?.id ?? '',
    nameOf: (_, id) => DemoPersona.values.where((p) => p.memberId == id).firstOrNull?.person.name,
    mayAdminister: (_) => seeding || _administers(ref),
  );
  unawaited(store.place(demoPracticeSpaceId,
      recordId: '$demoPracticeSpaceId-client-record-3',
      reason: 'A question about the last bill is still open.',
      requestId: 'demo-hold-0'));
  seeding = false;
  return store;
});

/// The Demo's disposal, over the same records and the same holds.
Override clientRecordDisposalFromDemo(DemoClientNames nameOf) => clientRecordDisposalRepositoryProvider.overrideWith((ref) {
  ref.keepAlive();
  return InMemoryClientRecordDisposal(
    records: _keeper(ref, nameOf),
    now: ref.read(clockProvider).now,
    timezoneOf: (_) => ref.read(currentWorkspaceProvider).value?.timezone,
    mayAdminister: (_) => _administers(ref),
    holds: (ref.watch(clientRecordHoldsRepositoryProvider) as InMemoryClientRecordHolds).isHeld,
  );
});
