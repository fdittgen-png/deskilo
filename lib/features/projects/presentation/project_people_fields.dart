// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two people of the projects editor: the customer of a project and the supplier of an entry. Each field reads its
// names itself while the form is open, so a list that answers late fills, and one that could not be read says why with
// Try again; what was typed in the other fields stays.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/dropdown_new_item.dart';
import '../../money/presentation/screens/money_view_data.dart';
import '../../money/presentation/widgets/new_billing_customer.dart';
import '../../money/presentation/widgets/new_supplier.dart';
import '../../money/providers/billing_customer_providers.dart';
import '../../money/providers/supplier_providers.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project_rules.dart';
import 'project_contacts.dart';
import 'project_editor_state.dart';

/// The customer of the project [editor] files, one of the active ones or a new one.
class ProjectCustomerField extends ConsumerWidget {
  const ProjectCustomerField({super.key, required this.editor, required this.onChosen});

  final ProjectEditorState editor;

  /// Told after the choice is kept, to draw the form again.
  final VoidCallback onChosen;

  /// Keeps [id] as the project's customer.
  void _choose(String? id) {
    editor.customer = id;
    onChosen();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final w = editor.request.workspaceId;
    final read = ref.watch(projectCustomerNamesProvider(w));
    final names = {...?read.value};
    return _NamesRead(
      read: read,
      retryKey: const ValueKey('project-customers-retry'),
      onRetry: () => ref.invalidate(billingCustomersProvider(w)),
      field: DropdownWithNew(
        fieldKey: ProjectField.customer,
        label: l10n.invoicingColCustomer,
        helper: read.isLoading && !read.hasValue ? l10n.projectsCustomersLoading : null,
        value: names.containsKey(editor.customer) ? editor.customer : null,
        items: [for (final c in names.entries) (c.key, c.value)],
        newLabel: l10n.spaceRentalNewCustomer,
        onNew: read.hasValue && MoneyViewData.mayManageBillingCustomers(ref)
            ? () async {
                final made = await addBillingCustomer(context, ref, w);
                if (made != null && context.mounted) _choose(made.subjectId);
              }
            : null,
        onChanged: _choose,
      ),
    );
  }
}

/// The supplier of the entry [editor] files: one of the active ones, a new one, or nobody for the person's own work.
class ProjectSupplierField extends ConsumerWidget {
  const ProjectSupplierField({super.key, required this.editor, required this.onChosen});

  final ProjectEditorState editor;

  /// Told after the choice is kept, to draw the form again.
  final VoidCallback onChosen;

  /// Keeps [id] as the entry's supplier; empty is the person's own work.
  void _choose(String? id) {
    editor.chooseSupplier(id == '' ? null : id);
    onChosen();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final w = editor.request.workspaceId;
    final read = ref.watch(projectSupplierNamesProvider(w));
    final names = {...?read.value};
    final entries = editor.request.scope.book.entriesOf(editor.project);
    final nobody = editor.sold ? '' : null;
    return _NamesRead(
      read: read,
      retryKey: const ValueKey('project-suppliers-retry'),
      onRetry: () => ref.invalidate(suppliersProvider(w)),
      field: DropdownWithNew(
        fieldKey: ProjectField.supplier,
        label: l10n.projectsFieldSupplier,
        helper: read.isLoading && !read.hasValue ? l10n.projectsSuppliersLoading : null,
        value: names.containsKey(editor.supplier) ? editor.supplier : nobody,
        items: [
          if (editor.sold) ('', l10n.projectsOwnWork),
          for (final s in names.entries) (s.key, [s.value, ...partnerRoles(entries, s.key)].join(' · ')),
        ],
        newLabel: l10n.projectsNewSupplier,
        onNew: read.hasValue && ref.watch(myPermissionsProvider).contains(WorkspacePermission.managePurchases)
            ? () async {
                final made = await addSupplier(context, ref, w);
                if (made != null && context.mounted) _choose(made);
              }
            : null,
        onChanged: _choose,
      ),
    );
  }
}

/// [field] over the names of [read], with the reason and Try again under it when they could not be read.
class _NamesRead extends StatelessWidget {
  const _NamesRead({required this.read, required this.field, required this.retryKey, required this.onRetry});

  final AsyncValue<Map<String, String>> read;
  final Widget field;
  final Key retryKey;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final error = read.hasValue ? null : read.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        field,
        if (error != null) ReadFailureBanner(error: error, retryKey: retryKey, onRetry: onRetry),
      ],
    );
  }
}
