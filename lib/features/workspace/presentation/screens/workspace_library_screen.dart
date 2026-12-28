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

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/row_menu.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/template_inspection.dart';
import '../../domain/workspace_template.dart';
import '../../providers/workspace_providers.dart';
import '../template_words.dart';
import '../widgets/save_template_sheet.dart';
import '../widgets/template_apply_sheet.dart';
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
        child: TemplateGallery(
          sections: [
            TemplateGallerySection(
              title: l10n.libraryStartFrom,
              templates: library,
              trailingFor: (t) => canPublish && workspace != null
                  ? TextButton(
                      key: ValueKey('library-apply-${t.key}'),
                      onPressed: () => _apply(context, ref, workspace.id, t),
                      child: Text(l10n.libraryPreviewChanges),
                    )
                  : null,
            ),
            TemplateGallerySection(
              title: l10n.libraryYours,
              templates: mine,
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
        ),
      ),
    );
  }

  /// #1280 S2 — the preview sheet decides what is applied; this only
  /// announces the result.
  Future<void> _apply(BuildContext context, WidgetRef ref, String workspaceId,
      WorkspaceTemplate t) async {
    final l10n = context.l10n;
    final count = await showTemplateApplySheet(context, ref, workspaceId, t);
    if (count == null || !context.mounted) return;
    AppSnack.success(
        context, l10n.libraryAppliedChanges(count));
  }

  Future<void> _menu(BuildContext context, WidgetRef ref,
      WorkspaceTemplate t, _LibraryAction action) async {
    final l10n = context.l10n;
    final repo = ref.read(workspaceRepositoryProvider);
    switch (action) {
      case _LibraryAction.share:
        await showTemplateShareSheet(context, ref, t);
      case _LibraryAction.private ||
          _LibraryAction.shared ||
          _LibraryAction.public:
        final v = action.visibility!;
        // #1658 — reaching more people is confirmed against what the
        // server says the template carries now; narrowing is not.
        if (templateVisibilityReach(v) > templateVisibilityReach(t.visibility)) {
          TemplateInspection? inspection;
          if (!await runGuarded(context,
              domain: 'workspace',
              message: 'template inspection failed',
              action: () async =>
                  inspection = await repo.inspectWorkspaceTemplate(t.id))) {
            return;
          }
          if (!context.mounted ||
              !await showTemplateWidenDialog(context,
                  inspection: inspection!, to: v)) {
            return;
          }
          if (!context.mounted) return;
        }
        if (await runGuarded(context,
            domain: 'workspace',
            message: 'template visibility failed',
            action: () => repo.setWorkspaceTemplateVisibility(t.id, v))) {
          ref.invalidate(workspaceTemplatesProvider);
        }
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
        if (ok == true && context.mounted &&
            await runGuarded(context,
                domain: 'workspace',
                message: 'delete template failed',
                action: () => repo.deleteWorkspaceTemplate(t.id))) {
          ref.invalidate(workspaceTemplatesProvider);
        }
    }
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
