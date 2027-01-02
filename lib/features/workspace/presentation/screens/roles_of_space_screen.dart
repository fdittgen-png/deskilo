// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1528 — the roles a workspace invented for itself.
//
// Distinct from `RolesScreen`, which is the matrix of the four the
// product decided (#513). This one lists what the SPACE added, and 0247
// refuses to let the two meet: a custom role may not take a built-in
// key, and an owner keeps every permission whatever the custom roles
// say.
//
// A role is never deleted here. It is put aside, because deleting one
// would take its assignments with it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/observe/command_outcome.dart';
import '../../../../core/observe/task_observer.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_role.dart';
import '../../domain/workspace_tasks.dart';
import '../../providers/workspace_providers.dart';
import '../../providers/workspace_roles_providers.dart';
import '../../providers/workspace_tax_reference.dart';
import '../widgets/role_editor_sheet.dart';
import '../widgets/role_holders_section.dart';
import 'roles_screen_labels.dart';

class RolesOfSpaceScreen extends ConsumerStatefulWidget {
  const RolesOfSpaceScreen({super.key});

  static const Key addKey = Key('roles-of-space-add');

  static Key rowKeyFor(String roleKey) => ValueKey('roles-of-space-$roleKey');

  @override
  ConsumerState<RolesOfSpaceScreen> createState() => _RolesOfSpaceScreenState();
}

class _RolesOfSpaceScreenState extends ConsumerState<RolesOfSpaceScreen> {
  bool _saving = false;

  Future<void> _edit(WorkspaceRole? role) async {
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    final locale = businessLanguageOf(workspace, workspaceTaxReference(ref));
    var saved = false; // #1884 B — a sheet closed unsaved is a step too
    // #4795 -- opens as a task: a sheet on a phone, a dialog or a side panel at the desk
    await showTask<void>(
      context,
      size: TaskSize.standard,
      builder: (sheetContext) => Consumer(builder: (_, sheet, _) => RoleEditorSheet(
        initial: role,
        // the server's answer; the sheet opens before it is read
        mayGive: sheet.watch(rightsIMayGiveProvider).settled,
        readOnly: !(sheet.watch(myMemberProvider).settled?.actsAsOwner ?? false),
        workspaceLocale: locale,
        saving: _saving,
        // #2085 — who holds it, given and taken back here too.
        holders: role != null &&
                ref
                    .read(enabledFeaturesSyncProvider)
                    .contains(WorkspaceFeature.roleAssignment)
            ? RoleHoldersSection(role: role, readOnly: role.builtin)
            : null,
        onSave: (draft) async {
          saved = true;
          Navigator.of(sheetContext).pop();
          await _save(workspace.id, draft, created: role == null);
        },
      )),
    );
    if (!saved && mounted) taskObserver.step(WorkspaceActions.cancelRoleEdit);
  }

  Future<void> _save(String workspaceId, WorkspaceRole draft,
      {required bool created}) async {
    final l10n = context.l10n;
    setState(() => _saving = true);
    final repository = ref.read(workspaceRolesRepositoryProvider);
    final attempt = taskObserver.attempt(WorkspaceActions.saveRole, payload: {
      'role_change': draft.builtin ? 'renamed' : (created ? 'created' : 'edited'),
    }); // #1884 B
    final ok = await runGuarded(
      context,
      domain: 'workspace',
      message: 'workspace role update failed',
      // Its own sentence: the server refuses a built-in key and an
      // unknown permission, and an owner needs to know THAT.
      errorText: l10n.roleEditorSaveFailed,
      // #2085 — the Administrator is renamed, never redefined.
      action: () => observeSetting(
          attempt,
          () => draft.builtin
              ? repository.renameAdministrator(workspaceId, draft.names)
              : repository.setRole(workspaceId, draft)),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    // a change that waits has kept the name and the place already
    ref.invalidate(workspaceRolesProvider);
    if (!ok) return;
    AppSnack.success(context, l10n.billingSaved);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final roles = ref.watch(workspaceRolesProvider);
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final locale = workspace == null ? 'en' : businessLanguageOf(workspace, watchWorkspaceTaxReference(ref));
    String may(WorkspaceRole role) => role.builtin
        ? l10n.roleBuiltInSubtitle
        : role.permissions.isEmpty
        ? '—'
        : role.permissions.map((p) => permissionLabel(l10n, p)).join(' · ');
    String state(WorkspaceRole role) => role.active ? '' : l10n.rolesOfSpaceInactive;
    // #4795 slice 3 -- a Records page: the space's roles in a table, the worded "Add" in the bar
    return MasterListPage(
      title: l10n.rolesOfSpaceTitle,
      intro: l10n.rolesOfSpaceSubtitle,
      create: ListNew(
        key: RolesOfSpaceScreen.addKey,
        label: l10n.rolesOfSpaceAdd,
        onPressed: _saving ? null : () => _edit(null),
      ),
      table: RecordsTable<WorkspaceRole>(
        tableId: 'roles-of-space',
        rows: roles.recordRows,
        state: roles.recordsState,
        error: roles.error,
        onRetry: () => ref.invalidate(workspaceRolesProvider),
        keyOf: (r) => r.key,
        searchText: (r) => '${r.nameIn(locale)} ${may(r)}',
        onOpen: (r) {
          if (!_saving) unawaited(_edit(r));
        },
        empty: Center(child: Text(l10n.rolesOfSpaceEmpty)),
        columns: [
          RecordColumn(
            id: 'role',
            label: l10n.workspaceConfigColRole,
            flex: 2,
            hideable: false,
            sortKey: (r) => r.nameIn(locale),
            cell: (_, r) => Text(r.nameIn(locale), key: RolesOfSpaceScreen.rowKeyFor(r.key), overflow: TextOverflow.ellipsis),
          ),
          RecordColumn(id: 'may', label: l10n.rolesOfSpaceColumnMay, rank: 1, flex: 5, cell: (_, r) => Text(may(r))),
          RecordColumn(id: 'state', label: l10n.masterListState, kind: RecordColumnKind.state, rank: 0, staysBeside: false, cell: (_, r) => Text(state(r))),
        ],
        cardBuilder: (context, r) => RecordCard<WorkspaceRole>(
          key: RolesOfSpaceScreen.rowKeyFor(r.key),
          row: r,
          title: r.nameIn(locale),
          subtitle: [may(r), if (!r.active) l10n.rolesOfSpaceInactive].join(' — '),
        ),
      ),
    );
  }
}
