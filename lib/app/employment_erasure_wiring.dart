// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an erasure means for the reader's own employment, given to the profile's preview: the bank account goes, the terms
// stay with the business.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/trace/trace_logger.dart';
import '../features/members/providers/employment_providers.dart';
import '../features/profile/domain/rights_request.dart';
import '../features/profile/providers/erasure_beside_seam.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// Names the reader's bank account and their terms in the business [workspaceId], where it keeps either.
Future<ErasurePreview> employmentErasure(WidgetRef ref, String workspaceId) async {
  if (!ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.employees)) return const ErasurePreview();
  try {
    final me = await ref.read(myMemberProvider.future);
    if (me == null) return const ErasurePreview();
    final own = await ref.read(employmentRepositoryProvider).of(workspaceId, me.id);
    return ErasurePreview(
      removed: [if (own.accountGiven) _account],
      retained: [if ((own.history ?? own.terms ?? const []).isNotEmpty) _terms],
    );
  } on Object catch (e, st) {
    // erasing cannot be taken back: what may be kept is named rather than left out
    TraceLogger.instance.warn('privacy', 'own employment unavailable for the erasure preview', error: e, stackTrace: st);
    return const ErasurePreview(removed: [_account], retained: [_terms]);
  }
}

const _account = ErasureStore(store: 'employee_bank_account');
const _terms = ErasureStore(store: 'employment_terms');
