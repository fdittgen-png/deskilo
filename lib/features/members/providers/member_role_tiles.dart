// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- the other roles a member holds in the business (the teacher they are, the supplier they are), drawn on
// their record. The members feature names the seam; the app fills it from the features that own each role
// (lib/app/member_roles_wiring.dart), so this feature imports none of them.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The role lines, in the order they are drawn, each given the business and the member: nothing when the member does
/// not hold the role, or the reader may not see it. None until the app gives them.
final memberRoleTilesProvider = Provider<List<Widget Function(String workspaceId, String memberId)>>(
  (ref) => const [],
);
