// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #937 — who owns a workspace the platform owner is not in: name and
// e-mail, with a copy action. The read is logged server-side.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../workspace/domain/workspace_overview.dart';
import '../../../workspace/providers/workspace_providers.dart';

Future<void> showWorkspaceOwnersSheet(
  BuildContext context,
  WidgetRef ref,
  WorkspaceOverview workspace,
) {
  Future<List<WorkspaceOwner>> fetch() => ref
      .read(workspaceRepositoryProvider)
      .fetchWorkspaceOwners(workspace.id)
      .then((list) {
    // #970 — demo mode blurs the owners' names and addresses.
    return list;
  });
  // The sheet's own read: Try again asks again, nothing outside it changes.
  var owners = fetch();
  return showAppSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      final l10n = context.l10n;
      final theme = Theme.of(context);
      return SafeArea(
        child: Padding(
          padding: AppSpacing.lgAll,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.profilesOwnersOf(workspace.name),
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.md),
              StatefulBuilder(builder: (context, setSheetState) =>
              FutureBuilder<List<WorkspaceOwner>>(
                future: owners,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return ReadFailureBanner(
                      error: snapshot.error!,
                      onRetry: () => setSheetState(() => owners = fetch()),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const LoadingView();
                  }
                  final rows = snapshot.data!;
                  if (rows.isEmpty) {
                    return Text(l10n.profilesOwnersNone);
                  }
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final owner in rows)
                        ListTile(
                          key: ValueKey('workspace-owner-${owner.memberId}'),
                          leading: const Icon(Icons.person_outline),
                          title: Text(owner.name),
                          subtitle: Text(owner.email),
                          trailing: IconButton(
                            key: ValueKey('workspace-owner-copy-email-${owner.memberId}'),
                            tooltip: l10n.profilesCopyEmail,
                            icon: const Icon(Icons.copy_outlined),
                            onPressed: () async {
                              await Clipboard.setData(
                                ClipboardData(text: owner.email),
                              );
                              if (context.mounted) {
                                AppSnack.success(
                                  context,
                                  l10n.profilesEmailCopied,
                                );
                              }
                            },
                          ),
                        ),
                    ],
                  );
                },
              )),
            ],
          ),
        ),
      );
    },
  );
}
