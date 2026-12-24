// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's client records, in the practice: a client of its practitioner with a record, a sensitive one, a consent
// given and one withdrawn, and who read them; three more clients with a record that is due, one that a hold keeps and one
// without a policy, for the disposal and the holds. Kept in memory under the server's rules for as long as the Demo is open,
// so that what one person of the cast opens stands in the list another one reads.
import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../core/demo/demo_persona.dart';
import '../../core/demo/demo_space_ids.dart';
import '../../core/time/clock.dart';
import '../../features/members/data/in_memory_client_records.dart';
import '../../features/members/domain/client_consent.dart';
import '../../features/members/domain/client_record.dart';
import '../../features/members/domain/client_record_repository.dart';
import '../../features/members/providers/client_record_providers.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../feature_sheets_wiring.dart' show clientRecordRightsHeld;

/// The practice's client whose record the Demo tells about.
@visibleForTesting
const demoRecordClient = 'practice-member-1';

/// The clients of the disposal: one whose record is due, one whose record a hold keeps, one whose record has no policy.
@visibleForTesting
const demoDueClient = 'practice-member-2', demoHeldClient = 'practice-member-3', demoReviewClient = 'practice-member-4';

/// The policies of the practice for its ordinary and its sensitive records, by their ids.
const demoPolicyOfRecords = 'practice-client-record-policy', demoPolicyOfSensitive = 'practice-sensitive-record-policy';

/// The client records of the Demo in place of the server's: whoever looks at the Demo acts as that member, with the
/// rights they hold at that moment. It lives as long as the Demo does.
final Override clientRecordsFromDemo = clientRecordRepositoryProvider.overrideWith((ref) {
  ref.keepAlive();
  // the seeded acts are the practitioner's, some weeks ago; everything after them is the visitor's, now
  final clock = ref.read(clockProvider);
  int? daysAgo = 0;
  String? me() => ref.read(myMemberProvider).value?.id;
  final store = InMemoryClientRecords(
    now: () => clock.now().subtract(Duration(days: daysAgo ?? 0)),
    writer: () => daysAgo == null ? me() ?? '' : DemoPersona.admin.memberId,
    held: (_) => daysAgo != null
        ? const {
            ClientRecordRight.read,
            ClientRecordRight.recordConsent,
          }
        : ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.clientRecords)
        ? clientRecordRightsHeld(ref.read(myPermissionsProvider))
        : const {},
    // the practice makes no appointments, so nobody reads a record around one: its author and the administrator do
    teaches: (_, _) => false,
    nameOf: (_, id) => DemoPersona.values.where((p) => p.memberId == id).firstOrNull?.person.name,
  );
  _seed(store, at: (days) => daysAgo = days);
  daysAgo = null;
  return store;
});

/// Writes the practitioner's records, each act [at] so many days ago. The store acts at once, before its
/// answers are waited for, so the seed is whole when this returns.
void _seed(InMemoryClientRecords store, {required void Function(int days) at}) {
  const space = demoPracticeSpaceId;
  void create(String id, String purpose, ClientRecordCategory category,
          {String client = demoRecordClient, String? policy = demoPolicyOfRecords}) =>
      unawaited(store.create(space,
      memberId: client,
      purpose: purpose,
      category: category,
      policyId: policy,
      requestId: 'demo-record-$id'));
  void note(int record, String id, String body, ClientRecordCategory category, {int over = 0}) =>
      unawaited(store.writeNote(
          space,
          ClientNoteDraft(
              recordId: '$space-client-record-$record',
              noteId: 'demo-note-$id',
              expectedRevision: over,
              category: category,
              body: body),
          requestId: 'demo-note-$id-$over'));
  void consent(String purpose, ConsentDecision decision, {int over = 0}) => unawaited(store.recordConsent(
      space,
      demoRecordClient,
      ConsentDraft(purpose: purpose, documentVersion: '2026-01', decision: decision, evidence: 'Paper form'),
      expectedVersion: over,
      requestId: 'demo-consent-$purpose-$over'));

  at(40);
  create('0', 'Advice sessions', ClientRecordCategory.operational);
  note(0, 'papers', 'Wants the papers by e-mail.', ClientRecordCategory.operational);
  consent('Notes of our talks', ConsentDecision.given);
  consent('Newsletter', ConsentDecision.given);
  at(33);
  note(0, 'papers', 'Wants the papers by post.', ClientRecordCategory.operational, over: 1);
  create('1', 'Personal arrangements', ClientRecordCategory.sensitive, policy: demoPolicyOfSensitive);
  note(1, 'calls', 'Would rather not be called at work.', ClientRecordCategory.sensitive);
  at(12);
  consent('Newsletter', ConsentDecision.withdrawn, over: 1);
  unawaited(store.recordsOf(space, demoRecordClient));
  unawaited(store.read(space, '$space-client-record-0'));
  // more than the 24 months of the policy ago, on whatever day the Demo is opened
  at(800);
  create('2', 'First advice', ClientRecordCategory.operational, client: demoDueClient);
  note(2, 'first', 'Asked how to begin.', ClientRecordCategory.operational);
  at(790);
  create('3', 'Advice on moving', ClientRecordCategory.operational, client: demoHeldClient);
  note(3, 'moving', 'Moves in spring.', ClientRecordCategory.operational);
  at(20);
  create('4', 'New enquiry', ClientRecordCategory.operational, client: demoReviewClient, policy: null);
}
