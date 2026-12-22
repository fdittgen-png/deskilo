// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's plans nobody chose, on the server's rules: a list that names
// itself, taken away only as it was read.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/workspace/domain/unchosen_plans_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'fake_workspace_state.dart';

/// Holds who has a plan nobody chose; empty unless a test or a seed says so.
mixin FakeUnchosenPlans on FakeWorkspaceState
    implements UnchosenPlansRepository {
  /// The monthly amount in minor units of each plan nobody chose, by member.
  final unchosenPlanFees = <String, int>{};

  UnchosenPlans get _unchosenNow => UnchosenPlans(
    people: [
      for (final MapEntry(:key, :value) in unchosenPlanFees.entries)
        UnchosenPlan(memberId: key, share: _fullShare, monthlyMinor: value),
    ],
    monthlyMinor: unchosenPlanFees.values.fold(0, (sum, fee) => sum + fee),
    revision: unchosenPlanFees.keys.join(' '),
  );

  @override
  Future<UnchosenPlans> fetchUnchosenPlans(String workspaceId) async =>
      _unchosenNow;

  @override
  Future<UnchosenPlansCleared> clearUnchosenPlans(
    String workspaceId,
    UnchosenPlans seen,
  ) async {
    if (seen.revision != _unchosenNow.revision) {
      throw const PostgrestException(
        message: 'the list of plans changed since it was read',
        code: DkCode.dk409,
      );
    }
    final cleared = unchosenPlanFees.keys.toSet();
    unchosenPlanFees.clear();
    if (cleared.contains(myMember.id)) {
      myMember = myMember.copyWith(subscriptionPct: 0);
    }
    for (final (i, m) in otherMembers.indexed) {
      if (cleared.contains(m.id)) {
        otherMembers[i] = m.copyWith(subscriptionPct: 0);
      }
    }
    return (changed: cleared.length, waiting: 0);
  }
}

/// The share somebody begins with when nobody chose one, in percent.
const _fullShare = 100;
