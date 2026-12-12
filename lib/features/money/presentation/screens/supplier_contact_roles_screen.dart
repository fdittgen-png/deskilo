// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4518 -- Master data › Contact roles: the roles a business gives the contacts of its suppliers (orders, invoices, delivery, accounting,
// its own). It adds one, renames one, puts them in order and retires one that is no longer used (it stays on the contacts that hold it,
// and can be brought back). Nothing is deleted.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/supplier_contact_commands.dart';
import '../../domain/supplier_contact.dart';
import '../../providers/bank_statement_providers.dart' show currentWorkspaceProvider;
import '../../providers/supplier_contact_providers.dart';
import '../supplier_contact_names.dart';
import '../widgets/ordered_names_table.dart';

/// What the refusal of a change says.
String _problemText(AppLocalizations l10n, SupplierContactProblem problem) => switch (problem) {
  SupplierContactProblem.nameTaken => l10n.supplierContactRoleNameTaken,
  SupplierContactProblem.nameRequired => l10n.supplierContactRoleNameRequired,
  _ => l10n.supplierContactSaveFailed,
};

class SupplierContactRolesScreen extends ConsumerWidget {
  const SupplierContactRolesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    // #4795 slice 3 -- a Records page: the names in the business's order, the worded "New" in the bar
    return MasterListPage(
      title: l10n.supplierContactRolesTitle,
      intro: l10n.supplierContactRolesSubtitle,
      create: ListNew(
        key: const ValueKey('supplier-contact-role-add'),
        label: l10n.supplierContactRoleAdd,
        onPressed: workspace == null ? null : () => _Editor.open(context, ref, workspace.id, null),
      ),
      actions: [HelpDot(l10n.supplierContactRolesTitle, anchor: MoneyHelpAnchor.moneySupplierContacts)],
      table: workspace == null ? const LoadingView() : _table(context, ref, workspace.id),
    );
  }

  Widget _table(BuildContext context, WidgetRef ref, String workspaceId) {
    final commands = ref.read(supplierContactCommandsProvider);
    Future<void> done(SupplierContactProblem? problem) async {
      if (context.mounted) await _Editor.done(context, ref, workspaceId, problem);
    }

    return OrderedNamesTable<SupplierContactRole>(
      prefix: 'supplier-contact-role',
      read: ref.watch(supplierContactRolesProvider(workspaceId)),
      of: (c) => (id: c.id, name: supplierContactRoleName(context.l10n, c), builtIn: c.builtIn, retired: c.retired),
      empty: Text(context.l10n.supplierContactRolesEmpty, key: const ValueKey('supplier-contact-roles-none')),
      changes: OrderedNameChanges(
        open: (c) => _Editor.open(context, ref, workspaceId, c),
        move: (active, from, to) async => done(await commands.moveRole(workspaceId, active, from, to)),
        retire: (c, {required retired}) async => done(await commands.setRoleRetired(workspaceId, c.id, retired: retired)),
        retry: () => ref.invalidate(supplierContactRolesProvider(workspaceId)),
      ),
    );
  }
}

/// What the page does: the sheet of a role, and what the server refused of a change.
abstract final class _Editor {
  /// Says what the server refused, and reads the list again.
  static Future<void> done(BuildContext context, WidgetRef ref, String workspaceId, SupplierContactProblem? problem) async {
    ref.invalidate(supplierContactRolesProvider(workspaceId));
    if (problem != null && context.mounted) AppSnack.error(context, _problemText(context.l10n, problem));
  }

  static Future<void> open(BuildContext context, WidgetRef ref, String workspaceId, SupplierContactRole? role) async {
    final l10n = context.l10n;
    final commands = ref.read(supplierContactCommandsProvider);
    final fields = FormControllers({'roleName': role?.label ?? ''});
    await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: role == null ? l10n.supplierContactRoleNewTitle : l10n.supplierContactRoleEditTitle,
        submitLabel: MaterialLocalizations.of(ref.context).saveButtonLabel,
        submitKey: const ValueKey('supplier-contact-role-save'),
        onDispose: fields.dispose,
        validate: () => {
          if (fields.text('roleName').trim().isEmpty && !(role?.builtIn ?? false)) 'roleName': l10n.supplierContactRoleNameRequired,
        },
        onSubmit: () async {
          final problem = await commands.saveRole(workspaceId, id: role?.id, label: fields.text('roleName'));
          ref.invalidate(supplierContactRolesProvider(workspaceId));
          return problem == null ? null : _problemText(l10n, problem);
        },
        builder: (context, refresh) => [
          AppTextField(
            key: const ValueKey('supplier-contact-role-name'),
            controller: fields['roleName'],
            fieldKey: 'roleName',
            label: l10n.supplierContactRoleName,
              autofocus: true,
          ),
        ],
      ),
    );
  }
}
