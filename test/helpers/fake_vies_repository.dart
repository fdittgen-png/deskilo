// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/core/demo/data/fixture_clock.dart';
import 'package:deskilo/features/money/domain/vies_check.dart';
import 'package:deskilo/features/money/domain/vies_repository.dart';

/// #2354 — VIES checks in memory. Demo never reaches VIES, so a check it
/// is asked to make is an honest outage, never an invented "valid".
class FakeViesRepository implements ViesRepository {
  /// memberId → the last check; tests seed it.
  final Map<String, ViesCheck> checks = {};

  @override
  Future<ViesCheck> fetchViesCheck(String memberId) async =>
      checks[memberId] ?? ViesCheck.none;

  @override
  Future<ViesCheck> checkVies(String workspaceId, String memberId, {String? numberId}) async =>
      checks[memberId] = ViesCheck(
        vatId: checks[memberId]?.vatId ?? '',
        status: ViesStatus.unavailable,
        checkedAt: kTestNow,
        detail: 'demo',
      );
}
