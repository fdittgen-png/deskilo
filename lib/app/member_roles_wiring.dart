// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- the roles drawn on a member's record, given by the features that own them: the teacher (sessions), the
// customer somebody who left still is and the supplier (money); and, on a teacher's record, the DesKilo business the teacher is (money, step 3). Composed here,
// where the features are, so members and sessions import none of them.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/members/providers/end_membership_seam.dart';
import '../features/members/providers/member_absence_seam.dart';
import '../features/members/providers/member_role_tiles.dart';
import '../features/money/domain/party_link.dart';
import '../features/money/presentation/widgets/former_member_customer_tile.dart';
import '../features/money/presentation/widgets/party_link_card.dart';
import '../features/money/presentation/widgets/supplier_party_member_card.dart';
import '../features/profile/providers/erasure_beside_seam.dart';
import '../features/sessions/presentation/person_absences.dart';
import '../features/sessions/presentation/widgets/session_room_hire_customer_card.dart';
import '../features/sessions/presentation/widgets/teacher_role_tile.dart';
import '../features/sessions/providers/practitioner_record_cards.dart';
import 'desk_members/end_membership_task.dart';
import 'employment_erasure_wiring.dart';
import 'employment_wiring.dart';

/// Puts the role lines and the teacher's business card in a scope's overrides (main.dart, the demo container, the
/// test helpers).
final List<Override> memberRolesFromFeatures = [
  memberRoleTilesProvider.overrideWithValue([
    (workspaceId, memberId) => TeacherRoleTile(workspaceId: workspaceId, memberId: memberId),
    (workspaceId, memberId) => FormerMemberCustomerTile(workspaceId: workspaceId, memberId: memberId),
    (workspaceId, memberId) => SupplierRoleTile(workspaceId: workspaceId, memberId: memberId),
  ]),
  endMembershipOpenerProvider.overrideWithValue(showEndMembership),
  erasureBesideProvider.overrideWithValue(employmentErasure),
  employmentReaderFromApp,
  memberAbsenceSectionProvider.overrideWithValue(
    (workspaceId, memberId, name) =>
        PersonAbsences(workspaceId: workspaceId, person: (memberId: memberId, name: name)),
  ),
  practitionerRecordCardsProvider.overrideWithValue([
    (workspaceId, id, name) =>
        PartyLinkCard(workspaceId: workspaceId, kind: PartyLinkKind.teacher, subjectId: id, subjectName: name),
    (workspaceId, id, name) => SessionRoomHireCustomerCard(workspaceId: workspaceId, practitionerId: id, name: name),
  ]),
];
