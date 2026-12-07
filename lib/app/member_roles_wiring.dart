// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- the roles drawn on a member's record, given by the features that own them: the teacher (sessions) and the
// supplier (money). Composed here, where all three features are, so members imports neither.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/members/providers/member_role_tiles.dart';
import '../features/money/presentation/widgets/supplier_party_member_card.dart';
import '../features/sessions/presentation/widgets/teacher_role_tile.dart';

/// Puts the role lines in a scope's overrides (main.dart, the demo container, the test helpers).
final Override memberRolesFromFeatures = memberRoleTilesProvider.overrideWithValue([
  (workspaceId, memberId) => TeacherRoleTile(workspaceId: workspaceId, memberId: memberId),
  (workspaceId, memberId) => SupplierRoleTile(workspaceId: workspaceId, memberId: memberId),
]);
