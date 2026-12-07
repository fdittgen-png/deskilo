// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- the other roles a member holds in the business (the teacher they are, the supplier they are), drawn on
// their record. The members feature names the seam; the app fills it from the features that own each role
// (lib/app/member_roles_wiring.dart), so this feature imports none of them.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One role's line on a member's record: nothing when the member does not hold it, or the reader may not see it.
typedef MemberRoleTile = Widget Function(String workspaceId, String memberId);

/// The role lines, in the order they are drawn; none until the app gives them.
final memberRoleTilesProvider = Provider<List<MemberRoleTile>>((ref) => const []);
