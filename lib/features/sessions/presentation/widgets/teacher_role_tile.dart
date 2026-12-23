// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- on a member's record: the teacher they also are, for those who read the teachers. Nothing for anyone else.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/settled_value.dart';
import '../../providers/session_providers.dart';

class TeacherRoleTile extends ConsumerWidget {
  const TeacherRoleTile({super.key, required this.workspaceId, required this.memberId});

  final String workspaceId;
  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final teachers = ref.watch(sessionPractitionersProvider(workspaceId)).shownRead(filming: ref.watch(recordingPrivacyProvider)).value ?? const []; // empty-ok: a failed read draws no role line, as one the reader may not see
    final teacher = teachers.where((t) => t.memberId == memberId && !t.retired).firstOrNull;
    if (teacher == null) return const SizedBox.shrink();
    return ListTile(
      key: ValueKey('member-role-teacher-${teacher.id}'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.school_outlined),
      title: Text(context.l10n.memberRoleTeacher(teacher.displayName)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push(Routes.sessionPractitioners),
    );
  }
}
