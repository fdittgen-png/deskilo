// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1652 — an invitation kept for THIS server across the switch to it. #4746 -- apart from the onboarding screen's
// state, which puts it in the field and selects Join; nothing is joined.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/backend/backend_settings.dart';
import '../../../../../core/trace/trace_logger.dart';
import '../../../application/pending_invitation.dart';

/// The invitation kept for the active server, or null: none, or the storage is unavailable (traced).
Future<String?> keptInvitationText(WidgetRef ref) async {
  try {
    final active = await ref.read(activeBackendProvider.future);
    return await ref.read(pendingInvitationsProvider).offeredOn(active);
  } on Object catch (e, st) {
    // Storage unavailable: the field stays empty.
    TraceLogger.instance.warn('workspace', 'kept invitation unreadable', error: e, stackTrace: st);
    return null;
  }
}
