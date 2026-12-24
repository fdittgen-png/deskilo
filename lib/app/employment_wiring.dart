// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the employment is given by the app: the server of the selected business, and who reads with which rights.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/members/data/supabase_employment_repository.dart';
import '../features/members/providers/employment_providers.dart';
import '../features/workspace/domain/member.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// The live employment, on the selected business's client (main.dart).
final Override employmentFromApp = employmentRepositoryProvider.overrideWith(
  (ref) => SupabaseEmploymentRepository(ref.watch(selectedWorkspaceClientProvider)),
);

/// The reader: the membership and the rights they hold in the selected business at this moment.
final Override employmentReaderFromApp = employmentReaderProvider.overrideWith((ref) {
  final me = ref.watch(myMemberProvider).value;
  final held = ref.watch(myPermissionsProvider);
  return (
    featureOn: ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.employees),
    memberId: me?.status == MemberStatus.active ? me?.id : null,
    viewPay: held.contains(WorkspacePermission.viewPay),
    managePay: held.contains(WorkspacePermission.managePay),
    ownerSide: me?.actsAsOwner ?? false,
  );
});
