// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/observe/command_outcome.dart';
import '../../../../core/observe/task_observer.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/read_only_chip.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/role_assignment.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_permission.dart';
import '../../domain/workspace_role.dart';
import '../../domain/workspace_tasks.dart';
import '../../providers/workspace_providers.dart';
import '../../providers/workspace_roles_providers.dart';
import '../../providers/workspace_tax_reference.dart';
import '../widgets/role_editor_sheet.dart';
import '../widgets/role_right_lock.dart';
import '../widgets/roles_desk.dart';
import 'roles_screen_labels.dart';

/// #513 — the CENTRAL role management: one matrix, roles × permissions.
///
///  * The OWNER row is locked — owners always hold everything.
///  * Whoever holds [WorkspacePermission.manageRoles] edits the other
///    rows (co-owner may hold LESS than an owner; the owner decides).
///  * Everyone else with any permission reads the matrix — their own
///    role highlighted — but cannot change a thing.
class RolesScreen extends ConsumerWidget {
  const RolesScreen({super.key});

  static const Key ownRolesKey = Key('roles-own-roles');


  static const Key renameAdministratorKey = Key('roles-rename-administrator');

  String _roleLabel(
    AppLocalizations l10n,
    PermissionRole role, {
    required String administrator,
  }) =>
      switch (role) {
        PermissionRole.owner => l10n.roleOwner,
        PermissionRole.coOwner => l10n.memberCoOwnerChip,
        PermissionRole.admin => administrator,
        PermissionRole.member => l10n.baseRoleUser,
      };

  Future<void> _toggle(
    BuildContext context,
    WidgetRef ref, {
    required PermissionRole role,
    required WorkspacePermission permission,
    required Set<WorkspacePermission> current,
  }) async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    // #1089 — what changed, not what the screen remembers. Sending the
    // recomputed list made every toggle a write of the WHOLE role, so a
    // permission somebody else granted or an owner removed while this
    // screen was open came back or vanished with the next tap here.
    final enabled = !current.contains(permission);
    final lock = RoleRightLock.of(permission, held: !enabled, mayGive: ref.read(rightsIMayGiveProvider).settled);
    if (lock == RoleRightLock.takeAwayOnly && !await RoleRightTakeAway.confirm(context, permission)) return;
    if (!context.mounted) return;
    // #1884 B — the task recorder: which permission, for which built-in
    // role, which way; the attempt first, the real result after.
    final attempt = taskObserver.attempt(WorkspaceActions.togglePermission,
        target: permission.wireName,
        payload: {'role_kind': role.wireName, 'switch_to': enabled ? 'on' : 'off'});
    await runGuarded(
      context,
      domain: 'workspace',
      message: 'role permissions update failed',
      errorText: l10n.workspaceGenericError,
      action: () async {
        await observeSetting(
            attempt,
            () => ref.read(workspaceRepositoryProvider).setRolePermission(
                  workspace.id,
                  role.wireName,
                  permission.wireName,
                  enabled: enabled,
                ));
        // The workspace CHAIN root — currentWorkspaceProvider derives
        // from it and would otherwise recompute from the stale list.
        ref.invalidate(myWorkspacesProvider);
      },
    );
  }

  /// #2085 — the owner renames the Administrator; what it may do stays
  /// in the matrix below.
  Future<void> _rename(
    BuildContext context,
    WidgetRef ref,
    WorkspaceRole role,
  ) async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    final locale = businessLanguageOf(workspace, workspaceTaxReference(ref));
    final draft = await showTask<WorkspaceRole>(
      context,
      size: TaskSize.standard,
      builder: (sheetContext) => RoleEditorSheet(
        initial: role,
        workspaceLocale: locale,
        onSave: (d) async => Navigator.of(sheetContext).pop(d),
      ),
    );
    if (draft == null) taskObserver.step(WorkspaceActions.cancelRoleEdit);
    if (draft == null || !context.mounted) return;
    final attempt = taskObserver.attempt(WorkspaceActions.saveRole,
        payload: {'role_change': 'renamed'}); // #1884 B
    final ok = await runGuarded(
      context,
      domain: 'workspace',
      message: 'administrator rename failed',
      errorText: l10n.roleEditorSaveFailed,
      action: () => observeSetting(
          attempt,
          () => ref
              .read(workspaceRolesRepositoryProvider)
              .renameAdministrator(workspace.id, draft.names)),
    );
    if (!ok) return;
    ref.invalidate(workspaceRolesProvider);
  }

  /// #3628 — the roles the desk lists: the base roles, then the space's own.
  List<DeskRole> _deskRoles(
    AppLocalizations l10n,
    List<WorkspaceRole> roles,
    String locale, {
    required String administrator,
    required bool ownRolesLink,
  }) =>
      [
      for (final role in PermissionRole.values)
        (
          id: role.wireName,
          name: _roleLabel(l10n, role, administrator: administrator),
          base: role,
          own: null,
        ),
      if (ownRolesLink)
        for (final own in roles)
          if (!own.builtin)
            (id: 'own-${own.key}', name: own.nameIn(locale), base: null, own: own),
    ];

  /// The way to the roles the business defines, the same on a phone and at the desk.
  Widget _ownRolesTile(BuildContext context) => ListTile(
    key: RolesScreen.ownRolesKey,
    leading: const Icon(Icons.badge_outlined),
    title: Text(context.l10n.rolesOwnRolesLink),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => context.push(Routes.settingsRolesOfThisSpace),
  );

  /// #3628 — the roles beside the chosen role's permissions.
  Widget _desk(
    BuildContext context,
    WidgetRef ref, {
    required Workspace? workspace,
    required ({bool canEdit, PermissionRole? role}) mine,
    required List<DeskRole> roles,
    required Widget? ownRoles,
  }) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: pageBar(context,
        title: l10n.rolesTitle,
        actions: [
          HelpDot(
            l10n.helpHintMembersTip4Topic,
            anchor: HelpAnchor.rolesMatrix,
          ),
        ],
      ),
      body: RolesDesk(
        workspace: workspace,
        canEdit: mine.canEdit,
        myRole: mine.role,
        intro: mine.canEdit ? l10n.rolesIntroEditor : l10n.rolesIntroReadOnly,
        roles: roles,
        onToggle: (role, permission, current) => _toggle(context, ref,
            role: role, permission: permission, current: current),
        onEditOwn: (_) => context.push(Routes.settingsRolesOfThisSpace),
        ownRoles: ownRoles,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final me = ref.watch(myMemberProvider).value;
    final myPerms = ref.watch(myPermissionsProvider);
    final canEdit = myPerms.contains(WorkspacePermission.manageRoles);
    final mayGive = ref.watch(rightsIMayGiveProvider).settled;
    final myRole = me == null ? null : permissionRoleOf(me);
    final features = ref.watch(enabledFeaturesSyncProvider);
    // #2085 — one Roles entry: the space's own roles are reached from
    // here, by whoever defines them or gives them.
    final roles =
        ref.watch(workspaceRolesProvider).value ?? const <WorkspaceRole>[];
    final locale = Localizations.localeOf(context).languageCode;
    final administrator =
        administratorName(roles, locale, l10n.roleAdmin);
    final renameable = features.contains(WorkspaceFeature.roleAssignment) &&
            (me?.actsAsOwner ?? false)
        ? administratorRole(roles)
        : null;
    final ownRolesLink = features.contains(WorkspaceFeature.roleAssignment) &&
        features.contains(WorkspaceFeature.customRoles) &&
        ((me?.actsAsOwner ?? false) || canEdit);

    // #3628 — at the desk the roles stand beside the chosen role's
    // permissions; a phone keeps the cards below.
    if (WindowClass.of(context).index >= WindowClass.expanded.index) {
      return _desk(context, ref,
          workspace: workspace,
          mine: (canEdit: canEdit, role: myRole),
          roles: _deskRoles(l10n, roles, locale,
              administrator: administrator, ownRolesLink: ownRolesLink),
          ownRoles: ownRolesLink ? _ownRolesTile(context) : null);
    }
    return Scaffold(
      appBar: pageBar(context,
        title: l10n.rolesTitle,
        actions: [
          HelpDot(
            l10n.helpHintMembersTip4Topic,
            anchor: HelpAnchor.rolesMatrix,
          ),
        ],
      ),
      // #4795 -- on a phone a sectioned page: each role a section, its name
      // with its marks, and a switch per permission in its card.
      body: SectionedPage(
        id: 'roles',
        header: [
          Text(
            canEdit ? l10n.rolesIntroEditor : l10n.rolesIntroReadOnly,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (ownRolesLink) Card(child: _ownRolesTile(context)),
        ],
        sections: [
          for (final role in PermissionRole.values)
            _roleSection(context, ref, role,
                state: (
                  granted: permissionsForRole(role, workspace),
                  locked: role == PermissionRole.owner || !canEdit,
                  mine: role == myRole,
                  mayGive: mayGive,
                ),
                label: _roleLabel(l10n, role, administrator: administrator),
                renameable: renameable),
        ],
      ),
    );
  }

  /// One role on a phone: its name and its marks (yours, locked, rename),
  /// and a switch per permission.
  PageSection _roleSection(
    BuildContext context,
    WidgetRef ref,
    PermissionRole role, {
    required ({Set<WorkspacePermission> granted, bool locked, bool mine, Set<WorkspacePermission>? mayGive}) state,
    required String label,
    required WorkspaceRole? renameable,
  }) {
    final l10n = context.l10n;
    final (:granted, :locked, :mine, :mayGive) = state;
    RoleRightLock lockOf(WorkspacePermission p) =>
        locked ? RoleRightLock.open : RoleRightLock.of(p, held: granted.contains(p), mayGive: mayGive);
    final marks = [
      if (mine) ReadOnlyChip(label: l10n.rolesYourRole, compact: true),
      // #2085 — the owner renames the Administrator.
      if (role == PermissionRole.admin && renameable != null)
        IconButton(
          key: renameAdministratorKey,
          icon: const Icon(Icons.edit_outlined),
          tooltip: l10n.roleRenameAdministrator,
          onPressed: () => _rename(context, ref, renameable),
        ),
      if (role == PermissionRole.owner)
        Icon(Icons.lock_outline,
            size: 16, color: Theme.of(context).colorScheme.onSurfaceVariant),
    ];
    return PageSection(
      id: role.wireName,
      title: label,
      action: marks.isEmpty
          ? null
          : Wrap(
              spacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: marks,
            ),
      children: [
        for (final permission in WorkspacePermission.values)
          CheckboxListTile(
            key: ValueKey('perm-${role.wireName}-${permission.wireName}'),
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            value: granted.contains(permission),
            onChanged: locked || lockOf(permission) == RoleRightLock.locked
                ? null
                : (_) => _toggle(context, ref,
                    role: role, permission: permission, current: granted),
            title: Text(permissionLabel(l10n, permission)),
            subtitle: switch (lockOf(permission).reason(l10n)) {
              final why? => Text(why),
              null => null,
            },
          ),
      ],
    );
  }
}
