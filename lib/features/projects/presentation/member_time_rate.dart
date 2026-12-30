// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rate a person who invoices the work gives their own hour, asked for where their time was refused without one.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/read_failure_words.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/member_time.dart';
import '../domain/project.dart';
import '../providers/project_providers.dart';
import 'project_team_rate.dart';

/// The member who reads, their place on the team, and why neither could be read.
typedef _OwnPlace = ({String? me, ProjectEntry? entry, String? failed});

/// Asks for the rate of the reader's own hour on [project], over the one that stands now. Null once it is saved; else what to
/// say: why it could not be asked for, or [stays] when the person left it open.
Future<String?> setOwnRate(
  WidgetRef ref,
  String workspaceId, {
  required MemberProject project,
  required String stays,
}) async {
  final at = ref.context, l10n = at.l10n;
  final (:me, :entry, :failed) = await guardRead<_OwnPlace>(
    domain: 'projects',
    message: 'the own place on the team was not read',
    read: () => _ownPlace(ref, workspaceId, project.id),
    fallback: (error) => (me: null, entry: null, failed: readFailureWords(l10n, error).text),
  );
  if (failed != null || !at.mounted) return failed;
  if (me == null) return l10n.memberTimeNotTheirs;
  final saved = entry == null
      // somebody took them off the team since: with the rate they are on it again
      ? await openAddMe(at, workspaceId, project, me: me)
      : await openOwnRate(at, workspaceId, entry, project: project.title);
  return saved ? null : stays;
}

/// Reads the place of the reader on the team of [project] anew: the page does not hold it, and a rate may have been set
/// elsewhere.
Future<_OwnPlace> _ownPlace(WidgetRef ref, String workspaceId, String project) async {
  final work = projectWorkProvider((workspaceId: workspaceId, project: project));
  ref.invalidate(work);
  // held while it is read: nothing on the page watches the work of a project
  final held = ref.listenManual(work.future, (_, _) {});
  try {
    final me = (await ref.read(myMemberProvider.future))?.id;
    final book = await held.read();
    final own = book.entries.where((e) => e.kind == ProjectKind.partner && me != null && e.worker == me);
    return (me: me, entry: own.firstOrNull, failed: null);
  } finally {
    held.close();
  }
}
