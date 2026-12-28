// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1120 — the workspace library. Two halves on one screen:
//
//   * what you may START FROM — builtin, public, and what others shared
//     with your address — each applied by name, never wiping the plan;
//   * YOUR templates — the snapshots this space published, with who may
//     see them, the people invited, and a way to take one back.
//
// Every read and every write is the server's decision (0199): a grant
// row never proves access, and a snapshot never carries prices, storage
// paths or the site. The screen shows and asks; it does not decide.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/row_menu.dart';
import '../../../../core/ui/open_modal.dart';
import '../../application/give_template_reach.dart';
import '../../domain/workspace_template.dart';
import '../../providers/workspace_providers.dart';
import '../template_words.dart';
import '../widgets/newer_version_notice.dart';
import '../widgets/save_template_sheet.dart';
import '../widgets/template_gallery.dart';
import '../widgets/template_share_sheet.dart';
import '../widgets/template_widen_dialog.dart';

class WorkspaceLibraryScreen extends ConsumerWidget {
  const WorkspaceLibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final me = ref.watch(myMemberProvider).value;
    final all = ref.watch(workspaceTemplatesProvider).value ?? const [];
    final mine = [for (final t in all) if (t.ownedBy(workspace?.id)) t];
    final library = [for (final t in all) if (!t.ownedBy(workspace?.id)) t];
    final canPublish = me?.actsAsOwner ?? false;

    return Scaffold(
      // #4795 -- the page's one main action is worded in its bar, never a floating button
      appBar: pageBar(
        context,
        title: l10n.libraryTitle,
        actions: [
          HelpDot(l10n.libraryTitle, anchor: HelpAnchor.exportLibrary),
          if (canPublish && workspace != null)
            pageBarAction(
              key: const ValueKey('library-save'),
              label: l10n.librarySaveAction,
              onPressed: () => showSaveTemplateSheet(context, ref, workspace.id),
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md)
            .add(const EdgeInsets.only(top: AppSpacing.md)),
        // #1280 S1 — the shared gallery: lazy, searchable, tag-filtered.
        child: Column(children: [
          const NewerVersionsUnread(),
          Expanded(child: TemplateGallery(
          sections: [
            TemplateGallerySection(
              title: l10n.libraryStartFrom,
              templates: library,
              noteFor: (t) => NewerVersionNotice(template: t),
              trailingFor: (t) => canPublish && workspace != null
                  ? TextButton(
                      key: ValueKey('library-apply-${t.key}'),
                      onPressed: () => NewerVersionNotice.openPreview(context, ref, workspace.id, t),
                      child: Text(l10n.libraryPreviewChanges),
                    )
                  : null,
            ),
            TemplateGallerySection(
              title: l10n.libraryYours,
              templates: mine,
              noteFor: (t) => NewerVersionNotice(template: t),
              trailingFor: (t) => canPublish
                  ? RowMenu(
                      keyPrefix: 'library-menu-${t.key}',
                      buttonKey: ValueKey('library-menu-${t.key}'),
                      expand: false,
                      actions: [
                        for (final (action, label) in [
                          (_LibraryAction.share, l10n.libraryShare),
                          (_LibraryAction.private, l10n.libraryVisibilityPrivate),
                          (_LibraryAction.shared, l10n.libraryVisibilityShared),
                          (_LibraryAction.public, l10n.libraryVisibilityPublic),
                          (_LibraryAction.delete, l10n.libraryDelete),
                        ])
                          RowAction(
                            id: action.name,
                            label: label,
                            destructive: action == _LibraryAction.delete,
                            // recorder-key-exempt: the RowMenu keys this entry <keyPrefix>-<id>
                            onSelected: () => _menu(context, ref, t, action),
                          ),
                      ],
                      child: const SizedBox.shrink(),
                    )
                  : null,
            ),
          ],
          )),
        ]),
      ),
    );
  }

  Future<void> _menu(BuildContext context, WidgetRef ref,
      WorkspaceTemplate t, _LibraryAction action) async {
    final l10n = context.l10n;
    final repo = ref.read(workspaceRepositoryProvider);
    switch (action) {
      case _LibraryAction.share: // reads the list again itself
        return showTemplateShareSheet(context, ref, t);
      case _LibraryAction.private ||
          _LibraryAction.shared ||
          _LibraryAction.public:
        final to = action.visibility!;
        await runGuarded(
          context,
          domain: 'workspace',
          message: 'template visibility failed',
          action: () => ref.read(giveTemplateReachProvider).give(
            t,
            to,
            confirm: (carried) async => context.mounted && await showTemplateWidenDialog(context, inspection: carried, to: to),
          ),
        );
      case _LibraryAction.delete:
        final ok = await showAppDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.libraryDelete),
            content: Text(l10n.libraryDeleteConfirm(templateName(l10n, t))),
            actions: [
              TextButton(
                  key: ValueKey('workspace-library-text-button-${action.name}'),
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel)),
              FilledButton(
                  key: const ValueKey('library-delete-confirm'),
                  onPressed: () => Navigator.of(ctx).pop(true),
                  child: Text(MaterialLocalizations.of(ctx).deleteButtonTooltip)),
            ],
          ),
        );
        if (ok != true || !context.mounted) return;
        await runGuarded(context,
            domain: 'workspace',
            message: 'delete template failed',
            action: () => repo.deleteWorkspaceTemplate(t.id));
    }
    if (context.mounted) ref.invalidate(workspaceTemplatesProvider);
  }
}

/// #4418 -- what a template's menu offers: share it, give it a reach, or
/// delete it.
enum _LibraryAction {
  share(null),
  private(TemplateVisibility.private),
  shared(TemplateVisibility.shared),
  public(TemplateVisibility.public),
  delete(null);

  const _LibraryAction(this.visibility);

  /// The reach this choice gives the template; null for share and delete.
  final TemplateVisibility? visibility;
}
