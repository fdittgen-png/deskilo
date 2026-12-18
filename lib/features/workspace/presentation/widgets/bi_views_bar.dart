// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1923 C — saved views on the Web-BI page: open, save, save as, rename,
// duplicate, delete, and the default a bare /bi opens (mine first, then
// the team's). Only a definition is saved — the question, never the
// figures or the rights — and a team view or the team default is
// offered only to someone who manages the workspace; the server checks
// it again. A refused write says why (someone saved it meanwhile, the
// name is taken, it is not yours) and the list is read again.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/kit/choice_menu.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_query.dart';
import '../../domain/bi_saved_view.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/bi_providers.dart';
import '../../providers/bi_view_actions.dart';
import '../../providers/workspace_providers.dart';
import 'bi_save_task.dart';
import 'bi_view_dialogs.dart';
import 'bi_view_failure_text.dart';

/// Opens [view] (its id goes into the address as `saved`) or, with
/// null, the product standard.
typedef BiOpenView = void Function(BiSavedView? view, BiQueryContext query);

class BiViewsBar extends ConsumerWidget {
  const BiViewsBar({
    super.key,
    required this.workspaceId,
    required this.query,
    required this.openId,
    required this.visibleModules,
    required this.today,
    required this.onOpen,
  });

  final String workspaceId;
  final BiQueryContext query;

  /// The `saved` address parameter: a view id, or null.
  final String? openId;

  /// The module ids this reader may see now.
  final Set<String> visibleModules;
  final DateTime today;
  final BiOpenView onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final views = ref.watch(biViewsProvider(workspaceId)).value ?? const [];
    final canManage = biCanShareViews(ref.watch(myPermissionsProvider));
    final open = views.where((v) => v.id == openId).firstOrNull;
    final opened = open?.check(visibleModules).query;
    final modified = open != null && opened != query;
    final menu = _ViewsMenu(
      context: context,
      l10n: l10n,
      workspaceId: workspaceId,
      query: query,
      today: today,
      visibleModules: visibleModules,
      onOpen: onOpen,
      views: views,
      open: open,
      canManage: canManage,
      actions: ref.read(biViewActionsProvider),
    );
    final items = menu.items();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        children: [
          ChoiceMenuButton<void Function()>(
            key: const ValueKey('bi-views'),
            tooltip: l10n.biViews,
            choices: () => items,
            onSelected: (action) => action(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.bookmarks_outlined),
                const SizedBox(width: AppSpacing.xs),
                // A long name or large text wraps instead of running off.
                Flexible(
                  child: Text(
                    open == null
                        ? l10n.biViewStandard
                        : menu.label(open),
                    key: const ValueKey('bi-views-current'),
                  ),
                ),
                const Icon(Icons.arrow_drop_down),
              ],
            ),
          ),
          if (modified)
            Text(
              l10n.biViewModified,
              key: const ValueKey('bi-views-modified'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}

/// The entries of the views menu: what each one does, written once and
/// built from the reads [BiViewsBar] already made.
class _ViewsMenu {
  _ViewsMenu({
    required this.context,
    required this.l10n,
    required this.workspaceId,
    required this.query,
    required this.today,
    required this.visibleModules,
    required this.onOpen,
    required this.views,
    required this.open,
    required this.canManage,
    required this.actions,
  });

  final BuildContext context;
  final AppLocalizations l10n;
  final String workspaceId;
  final BiQueryContext query;
  final DateTime today;
  final Set<String> visibleModules;
  final BiOpenView onOpen;
  final List<BiSavedView> views;
  final BiSavedView? open;
  final bool canManage;
  final BiViewActions actions;

  bool editable(BiSavedView v) =>
      v.scope == BiViewScope.private ? v.mine : canManage;

  String label(BiSavedView v) => '${v.name}${v.isDefault ? ' ★' : ''}';

  Future<void> run(Future<void> Function() write) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await write();
    } on BiViewRefused catch (e, st) {
      TraceLogger.instance.warn(
        'bi',
        'saved view write refused: ${e.failure.name}',
        error: e,
        stackTrace: st,
      );
      messenger.showSnackBar(
        SnackBar(content: Text(biViewFailureText(l10n, e.failure))),
      );
    }
  }

  List<MenuChoice<void Function()>> items() {
    final view = open;
    final myDefault = views.any(
      (v) => v.scope == BiViewScope.private && v.mine && v.isDefault,
    );
    final teamDefault = views.any(
      (v) => v.scope == BiViewScope.workspace && v.isDefault,
    );
    return [
      MenuChoice(
        key: const ValueKey('bi-views-standard'),
        value: () => onOpen(null, BiQueryContext.standard),
        label: l10n.biViewStandard,
      ),
      for (final scope in BiViewScope.values)
        if (views.any((v) => v.scope == scope)) ..._scopeEntries(scope),
      if (view != null && editable(view)) _save(view),
      _saveAs(divided: view == null || !editable(view)),
      if (view != null) ..._openViewEntries(view),
      if (myDefault)
        MenuChoice(
          key: const ValueKey('bi-views-clear-my-default'),
          value: () => run(
            () => actions.setDefault(workspaceId, BiViewScope.private, null),
          ),
          label: l10n.biViewClearMyDefault,
        ),
      if (teamDefault && canManage)
        MenuChoice(
          key: const ValueKey('bi-views-clear-team-default'),
          value: () => run(
            () => actions.setDefault(workspaceId, BiViewScope.workspace, null),
          ),
          label: l10n.biViewClearTeamDefault,
        ),
    ];
  }

  List<MenuChoice<void Function()>> _scopeEntries(BiViewScope scope) => [
    MenuChoice(
      key: ValueKey('bi-views-heading-${scope.name}'),
      enabled: false,
      dividerBefore: true,
      label: scope == BiViewScope.private ? l10n.biViewsMine : l10n.biViewsTeam,
    ),
    for (final v in views.where((v) => v.scope == scope))
      MenuChoice(
        key: ValueKey('bi-views-open-${v.id}'),
        value: () {
          final check = v.check(visibleModules);
          if (check.query == null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(l10n.biViewUnreadable)),
            );
            return;
          }
          onOpen(v, check.query!);
          if (v.withheld > 0) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(l10n.biViewWithheld(v.withheld))),
            );
          }
          if (check.incompatibleCards.isNotEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  l10n.biViewCardsIncompatible(
                    check.incompatibleCards.length,
                  ),
                ),
              ),
            );
          }
        },
        label: label(v),
      ),
  ];

  MenuChoice<void Function()> _save(BiSavedView view) => MenuChoice(
    key: const ValueKey('bi-views-save'),
    dividerBefore: true,
    value: () => run(() async {
      final saved = await actions.save(
        workspaceId,
        over: view,
        scope: view.scope,
        name: view.name,
        definition: biSavedDefinition(view, query),
      );
      onOpen(saved, query);
    }),
    label: l10n.commonSave,
  );

  MenuChoice<void Function()> _saveAs({required bool divided}) => MenuChoice(
    key: const ValueKey('bi-views-save-as'),
    dividerBefore: divided,
    value: () => run(() async {
      final answer = await showTask<BiSaveAnswer>(
        context,
        size: TaskSize.standard,
        builder: (_) => BiSaveTask(
          query: query,
          today: today,
          canShare: canManage,
          initialName: '',
        ),
      );
      if (answer == null) return;
      final saved = await actions.save(
        workspaceId,
        scope: answer.scope,
        name: answer.name,
        definition: BiViewDefinition.of(answer.query),
      );
      onOpen(saved, answer.query);
    }),
    label: l10n.biViewSaveAs,
  );

  List<MenuChoice<void Function()>> _openViewEntries(BiSavedView open) => [
    if (editable(open)) _rename(open),
    MenuChoice(
      key: const ValueKey('bi-views-duplicate'),
      value: () => run(() async {
        // A copy is the reader's own private one, never a shared
        // overwrite; a report stays the report it is.
        final copy = await actions.save(
          workspaceId,
          scope: BiViewScope.private,
          name: l10n.biViewCopyName(open.name),
          definition: biSavedDefinition(open, query),
        );
        onOpen(copy, query);
      }),
      label: l10n.biViewDuplicate,
    ),
    if (open.scope == BiViewScope.private && open.mine && !open.isDefault)
      MenuChoice(
        key: const ValueKey('bi-views-my-default'),
        value: () => run(
          () => actions.setDefault(workspaceId, BiViewScope.private, open.id),
        ),
        label: l10n.biViewMakeMyDefault,
      ),
    if (open.scope == BiViewScope.workspace && canManage && !open.isDefault)
      MenuChoice(
        key: const ValueKey('bi-views-team-default'),
        value: () => run(
          () => actions.setDefault(workspaceId, BiViewScope.workspace, open.id),
        ),
        label: l10n.biViewMakeTeamDefault,
      ),
    if (editable(open)) _delete(open),
  ];

  MenuChoice<void Function()> _rename(BiSavedView open) => MenuChoice(
    key: const ValueKey('bi-views-rename'),
    value: () => run(() async {
      final name = await showAppDialog<String>(
        context: context,
        builder: (_) => BiNameDialog(initial: open.name),
      );
      if (name == null) return;
      await actions.save(
        workspaceId,
        over: open,
        scope: open.scope,
        name: name,
        definition: open.definition ?? BiViewDefinition.of(query),
      );
    }),
    label: l10n.biViewRename,
  );

  MenuChoice<void Function()> _delete(BiSavedView open) => MenuChoice(
    key: const ValueKey('bi-views-delete'),
    value: () => run(() async {
      final yes = await showAppDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          content: Text(l10n.biViewDeleteConfirm(open.name)),
          actions: [
            TextButton(
              key: const ValueKey('bi-view-delete-cancel'),
              onPressed: () => Navigator.of(dialog).pop(false),
              child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
            ),
            TextButton(
              key: const ValueKey('bi-views-delete-confirm'),
              onPressed: () => Navigator.of(dialog).pop(true),
              child: Text(l10n.biViewDelete),
            ),
          ],
        ),
      );
      if (yes != true) return;
      await actions.delete(workspaceId, open);
      onOpen(null, query);
    }),
    label: l10n.biViewDelete,
  );
}

/// Whether a reader holding [permissions] writes team views and the team
/// default: viewAnalytics (the page itself) and either workspaceSettings or
/// designDocuments. The server checks it again on every write.
bool biCanShareViews(Set<WorkspacePermission> permissions) =>
    permissions.contains(WorkspacePermission.workspaceSettings) ||
    permissions.contains(WorkspacePermission.designDocuments);
