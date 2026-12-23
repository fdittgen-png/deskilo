// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The class form asks the person who gives the class themselves, once, whether clients may read their name. It is asked
// while their practitioner record has not agreed; only they can agree, so nobody else is asked for them.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_commit_controls.dart';
import '../../workspace/providers/workspace_providers.dart' show myMemberProvider;
import '../domain/session_resources.dart';
import '../providers/session_booking_providers.dart' show sessionTeachersProvider;
import '../providers/session_providers.dart' show sessionPractitionersProvider, sessionResourceRepositoryProvider;

/// "Show my name to clients", for the reader's own practitioner record only; nothing for anybody else's, and nothing
/// once they agreed.
class SessionTeacherNameAsk extends ConsumerWidget {
  const SessionTeacherNameAsk({required this.workspaceId, required this.practitioner, super.key});

  final String workspaceId;

  /// The practitioner chosen for the class; null while none is.
  final SessionPractitioner? practitioner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = practitioner;
    final me = ref.watch(myMemberProvider).settled?.id;
    if (p == null || me == null || p.memberId != me || p.publicConsent) return const SizedBox.shrink();
    final l10n = context.l10n;
    return AppCommitSwitchRow(
      key: const ValueKey('session-teacher-show-name'),
      title: l10n.sessionTeacherShowName,
      subtitle: l10n.sessionTeacherShowNameNote,
      value: false,
      onCommit: (_) => _agree(context, ref, p.id),
    );
  }

  /// Keeps the agreement and reads the names again; the sentence for the switch when it was refused.
  Future<String?> _agree(BuildContext context, WidgetRef ref, String id) async {
    final l10n = context.l10n;
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      await ref.read(sessionResourceRepositoryProvider).agreeToBeNamed(workspaceId, id);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('sessions', 'a teacher could not agree to be named', error: e, stackTrace: st);
      return knownRefusalText(l10n, e) ?? l10n.sessionSaveFailed;
    }
    if (context.mounted) AppSnack.success(context, l10n.sessionTeacherNameShown);
    container
      ..invalidate(sessionPractitionersProvider(workspaceId))
      ..invalidate(sessionTeachersProvider(workspaceId));
    return null;
  }
}
