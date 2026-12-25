// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #937 — who owns a business the platform owner is not in: name and
// e-mail, with a copy action. The read is logged server-side.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/me_kit/me_face.dart';
import '../../../../core/ui/me_kit/me_peek.dart';
import '../../../../core/ui/me_kit/me_says.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../workspace/domain/workspace_overview.dart';
import '../../../workspace/providers/workspace_providers.dart';

Future<void> showWorkspaceOwnersSheet(BuildContext context, WorkspaceOverview workspace) => showAppSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _OwnersSheet(workspace: workspace),
);

class _OwnersSheet extends ConsumerStatefulWidget {
  const _OwnersSheet({required this.workspace});

  final WorkspaceOverview workspace;

  @override
  ConsumerState<_OwnersSheet> createState() => _OwnersSheetState();
}

class _OwnersSheetState extends ConsumerState<_OwnersSheet> {
  // The sheet's own read: Try again asks again, nothing outside it changes.
  late Future<List<WorkspaceOwner>> _owners = _fetch();

  Future<List<WorkspaceOwner>> _fetch() =>
      ref.read(workspaceRepositoryProvider).fetchWorkspaceOwners(widget.workspace.id);

  Future<void> _copy(WorkspaceOwner owner) async {
    await Clipboard.setData(ClipboardData(text: owner.email));
    if (mounted) AppSnack.success(context, context.l10n.profilesEmailCopied);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return MeSheet(
      title: l10n.profilesOwnersOf(widget.workspace.name),
      closeKey: const ValueKey('workspace-owners-close'),
      child: FutureBuilder<List<WorkspaceOwner>>(
        future: _owners,
        builder: (context, read) {
          if (read.error case final error?) {
            return ReadFailureBanner(
              error: error,
              onRetry: () {
                final again = _fetch();
                setState(() {
                  _owners = again;
                });
              },
            );
          }
          final owners = read.data;
          if (owners == null) return const LoadingView();
          if (owners.isEmpty) return MeNothing(icon: Icons.person_off_outlined, text: l10n.profilesOwnersNone);
          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: MeSpace.s4),
            children: [
              for (final owner in owners)
                ListTile(
                  key: ValueKey('workspace-owner-${owner.memberId}'),
                  leading: MeFace.person(owner.name),
                  title: Text(owner.name),
                  subtitle: Text(owner.email),
                  trailing: IconButton(
                    key: ValueKey('workspace-owner-copy-email-${owner.memberId}'),
                    tooltip: l10n.profilesCopyEmail,
                    icon: const Icon(Icons.copy_outlined),
                    onPressed: () => _copy(owner),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
