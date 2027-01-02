// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- the section of roles drawn on a member's and a customer's record; and, on a teacher's record, the DesKilo business the teacher is (money, step 3). Composed here,
// where the features are, so members and sessions import none of them.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/parties/roles_left_seam.dart';
import '../features/members/providers/end_membership_seam.dart';
import '../features/members/providers/member_absence_seam.dart';
import '../features/members/providers/member_roles_seam.dart';
import '../features/money/domain/party_link.dart';
import '../features/money/presentation/widgets/party_link_card.dart';
import '../features/money/providers/customer_roles_seam.dart';
import '../features/profile/providers/erasure_beside_seam.dart';
import '../features/sessions/presentation/person_absences.dart';
import '../features/sessions/presentation/widgets/session_room_hire_customer_card.dart';
import '../features/sessions/providers/practitioner_record_cards.dart';
import 'desk_members/end_membership_task.dart';
import 'employment_erasure_wiring.dart';
import 'employment_wiring.dart';
import 'member_coming_sessions.dart';
import 'person_roles/person_roles_section.dart';
import 'person_roles/roles_left.dart';
import 'record_joining/record_joining_section.dart';

/// What the person is here, and under it whether they are here twice.
Widget _withJoining(Widget roles, Widget joining) =>
    Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [roles, joining]);

/// Puts the role lines and the teacher's business card in a scope's overrides (main.dart, the demo container, the
/// test helpers).
final List<Override> memberRolesFromFeatures = [
  memberRolesSectionProvider.overrideWithValue(
    (workspaceId, memberId) => _withJoining(
      PersonRolesSection(who: (workspaceId: workspaceId, personId: memberId)),
      RecordJoiningSection(who: (workspaceId: workspaceId, personId: memberId)),
    ),
  ),
  customerRolesSectionProvider.overrideWithValue(
    (workspaceId, customer, onEdit) => _withJoining(
      PersonRolesSection(
        who: (workspaceId: workspaceId, personId: customer.subjectId),
        customer: customer,
        onEdit: onEdit,
      ),
      RecordJoiningSection(who: (workspaceId: workspaceId, personId: customer.subjectId), customer: customer),
    ),
  ),
  endMembershipOpenerProvider.overrideWithValue(showEndMembership),
  rolesLeftProvider.overrideWithValue(rolesLeftOf),
  erasureBesideProvider.overrideWithValue(employmentErasure),
  employmentReaderFromApp,
  memberAbsenceSectionProvider.overrideWithValue(
    (workspaceId, memberId, name) =>
        PersonAbsences(workspaceId: workspaceId, person: (memberId: memberId, name: name)),
  ),
  memberComingSessionsFromApp,
  practitionerRecordCardsProvider.overrideWithValue([
    (workspaceId, id, name) =>
        PartyLinkCard(workspaceId: workspaceId, kind: PartyLinkKind.teacher, subjectId: id, subjectName: name),
    (workspaceId, id, name) => SessionRoomHireCustomerCard(workspaceId: workspaceId, practitionerId: id, name: name),
  ]),
];
