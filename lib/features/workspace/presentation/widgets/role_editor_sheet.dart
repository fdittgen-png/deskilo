// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1528 — defining a role a workspace invents for itself.
//
// The permissions are CHOSEN from the catalogue, never typed: 0247
// validates every one against `role_permission_catalog()`, and a list of
// switches is the only shape where an owner cannot ask for something the
// product does not have.
//
// The key is written once and never again, like a question's (#1288):
// the people holding the role point at it, so a renamed key is a role
// nobody holds.
import 'package:flutter/material.dart';

import '../../../../core/i18n/country_names.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/workspace_permission.dart';
import '../../domain/workspace_role.dart';
import '../screens/roles_screen_labels.dart';
import 'role_right_lock.dart';

/// Edits [initial], or defines a new role when it is null.
class RoleEditorSheet extends StatefulWidget {
  const RoleEditorSheet({
    super.key,
    this.initial,
    required this.workspaceLocale,
    required this.onSave,
    this.saving = false,
    this.holders,
    this.mayGive,
    this.readOnly = false,
  });

  final WorkspaceRole? initial;

  /// The language the workspace reads; 0247 insists on a name in it.
  final String workspaceLocale;
  final Future<void> Function(WorkspaceRole role) onSave;
  final bool saving;

  /// #2085 — the members holding the role, shown under its permissions
  /// when the role already exists. Giving it takes effect at once and
  /// does not wait for Save.
  final Widget? holders;

  /// The rights the person may give a role, as the server says; null while that is not known, when nothing is locked and the
  /// server answers.
  final Set<WorkspacePermission>? mayGive;

  /// Somebody who may give the role but not change it: everything is shown as it is, nothing is saved.
  final bool readOnly;

  static const Key saveKey = Key('role-editor-save');
  static const Key missingKey = Key('role-editor-missing');
  static const Key keyFieldKey = Key('role-editor-key');
  static const Key builtInNoteKey = Key('role-editor-builtin-note');
  static const Key readOnlyNoteKey = Key('role-editor-read-only-note');
  static const Key activeKey = ValueKey('role-editor-sheet-editor-active');

  static Key nameKeyFor(String locale) => ValueKey('role-editor-name-$locale');
  static Key permissionKeyFor(WorkspacePermission p) =>
      ValueKey('role-editor-permission-${p.wireName}');

  @override
  State<RoleEditorSheet> createState() => _RoleEditorSheetState();
}

class _RoleEditorSheetState extends State<RoleEditorSheet> {
  static const _shipped = ['en', 'fr', 'de', 'es', 'it'];

  /// The languages a name can be given in, the one that is asked for first.
  late final _locales = [
    for (final l in _shipped)
      if (l == widget.workspaceLocale) l,
    for (final l in _shipped)
      if (l != widget.workspaceLocale) l,
  ];

  late final TextEditingController _key;
  late final Map<String, TextEditingController> _names;
  late Set<WorkspacePermission> _permissions;
  late bool _active;

  @override
  void initState() {
    super.initState();
    _key = TextEditingController(text: widget.initial?.key ?? '');
    _names = {
      for (final locale in _locales)
        locale: TextEditingController(text: widget.initial?.names[locale] ?? ''),
    };
    _permissions = {...?widget.initial?.permissions};
    _active = widget.initial?.active ?? true;
  }

  @override
  void dispose() {
    _key.dispose();
    for (final c in _names.values) {
      c.dispose();
    }
    super.dispose();
  }

  WorkspaceRole get _draft => WorkspaceRole(
        id: widget.initial?.id ?? '',
        key: _key.text.trim(),
        names: {
          for (final entry in _names.entries)
            if (entry.value.text.trim().isNotEmpty)
              entry.key: entry.value.text.trim(),
        },
        permissions: _permissions,
        sortOrder: widget.initial?.sortOrder ?? 0,
        active: _active,
        builtin: _builtin,
      );

  /// #2085 — the Administrator: only its name is edited here.
  bool get _builtin => widget.initial?.builtin ?? false;

  /// What the switch of [right] may still do, by what the role holds on the server: a right taken away here can be put back until
  /// it is saved.
  RoleRightLock _lockOf(WorkspacePermission right) =>
      RoleRightLock.of(right, held: widget.initial?.permissions.contains(right) ?? false, mayGive: widget.mayGive);

  /// Whether the role is put aside and would bring back rights the person may not give.
  bool get _staysAside {
    final mayGive = widget.mayGive;
    return !(widget.initial?.active ?? true) && mayGive != null && _permissions.any((p) => !mayGive.contains(p));
  }

  bool get _canSave =>
      !widget.saving &&
      roleProblem(_draft, widget.workspaceLocale) == null;

  /// What is still missing before the role can be saved, in words; null when nothing is.
  String? _missing(AppLocalizations l10n) => switch (roleProblem(_draft, widget.workspaceLocale)) {
    null => null,
    RoleProblem.key => l10n.roleEditorMissingKey,
    RoleProblem.builtIn => l10n.roleEditorKeyBuiltIn,
    RoleProblem.name => l10n.roleEditorMissingName(localizedLanguageName(l10n, widget.workspaceLocale)),
  };

  /// Whether the role is in use, and a switch for each right it adds; one the person may not give is locked and says why.
  List<Widget> _rights(AppLocalizations l10n, ThemeData theme) => [
    AppSwitchRow(
      key: RoleEditorSheet.activeKey,
      title: l10n.roleEditorActive,
      subtitle: _staysAside && !widget.readOnly ? l10n.roleActiveLocked : null,
      value: _active,
      onChanged: widget.saving || widget.readOnly || (_staysAside && !_active)
          ? null
          : (on) => setState(() => _active = on),
    ),
    const SizedBox(height: AppSpacing.sm),
    Text(
      l10n.roleEditorPermissions,
      style: theme.textTheme.labelLarge,
    ),
    // Chosen, never typed: 0247 validates every one against the
    // catalogue, and a list of switches cannot ask for a
    // permission the product does not have.
    for (final permission in WorkspacePermission.values)
      AppSwitchRow(
        key: RoleEditorSheet.permissionKeyFor(permission),
        title: permissionLabel(l10n, permission),
        subtitle: widget.readOnly ? null : _lockOf(permission).reason(l10n),
        value: _permissions.contains(permission),
        onChanged: widget.saving || widget.readOnly || _lockOf(permission) == RoleRightLock.locked
            ? null
            : (on) => setState(() {
                  if (on) {
                    _permissions.add(permission);
                  } else {
                    _permissions.remove(permission);
                  }
                }),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.xl,
          right: AppSpacing.xl,
          bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpacing.xl,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.readOnly)
                Text(l10n.roleEditorOwnersOnly, key: RoleEditorSheet.readOnlyNoteKey, style: theme.textTheme.bodyMedium),
              if (widget.initial == null)
                AppTextField(
                  key: RoleEditorSheet.keyFieldKey,
                  controller: _key,
                  autocorrect: false,
                  label: l10n.repartitionWeight,
                  helper: l10n.roleEditorKeyHelp,
                  onChanged: (_) => setState(() {}),
                ),
              const SizedBox(height: AppSpacing.md),
              for (final locale in _locales)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: AppTextField(
                    key: RoleEditorSheet.nameKeyFor(locale),
                    controller: _names[locale]!,
                    label: l10n.roleEditorNameFor(locale),
                    readOnly: widget.readOnly,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              if (_builtin)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text(
                    l10n.roleBuiltInNote,
                    key: RoleEditorSheet.builtInNoteKey,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              if (!_builtin) ..._rights(l10n, theme),
              if (widget.holders case final holders?) ...[
                const Divider(height: AppSpacing.xl),
                holders,
              ],
              if (!widget.readOnly) ...[
                const SizedBox(height: AppSpacing.lg),
                if (_missing(l10n) case final missing?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: Text(missing, key: RoleEditorSheet.missingKey, style: theme.textTheme.bodyMedium),
                  ),
                FilledButton(
                  key: RoleEditorSheet.saveKey,
                  onPressed: _canSave ? () => widget.onSave(_draft) : null,
                  child: Text(l10n.roleEditorSave),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
