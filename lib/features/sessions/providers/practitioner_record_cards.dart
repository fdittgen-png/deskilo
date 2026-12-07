// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 3 -- what other features draw on a teacher's record (the DesKilo business the teacher is). The sessions
// feature names the seam; the app fills it (lib/app/member_roles_wiring.dart), so sessions imports none of them.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The cards on a teacher's record, in the order they are drawn, each given the business, the teacher's id and name.
/// None until the app gives them.
final practitionerRecordCardsProvider =
    Provider<List<Widget Function(String workspaceId, String practitionerId, String name)>>((ref) => const []);
