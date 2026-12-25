// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The people of the projects editor: the customer of a project, who leads it, and the supplier of an entry. Each field reads its
// names itself while the form is open, so a list that answers late fills, and one that could not be read says why with
// Try again; what was typed in the other fields stays.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/customer_name_text.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/dropdown_new_item.dart';
import '../../money/presentation/widgets/new_billing_customer.dart';
import '../../money/presentation/widgets/new_supplier.dart';
import '../../money/providers/billing_customer_providers.dart';
import '../../money/providers/supplier_providers.dart';
import '../../workspace/domain/member.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project_rules.dart';
import 'project_contacts.dart';
import 'project_editor_state.dart';

/// The customer of the project [editor] files: one of the active ones, the one the project holds, or a new one.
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
    final read = ref.watch(projectCustomersProvider(w));
    final names = offeredContacts({...?read.value}, held: editor.held?.customer);
    return _NamesRead(
      read: read,
      retryKey: const ValueKey('project-customers-retry'),
      onRetry: () => ref.invalidate(billingCustomersProvider(w)),
      field: WithNewBillingCustomer(
        workspaceId: w,
        onMade: (c) => _choose(c.subjectId),
        builder: (add) => DropdownWithNew(
          fieldKey: ProjectField.customer,
          label: l10n.invoicingColCustomer,
          helper: read.isLoading && !read.hasValue ? l10n.projectsCustomersLoading : null,
          value: names.containsKey(editor.customer) ? editor.customer : null,
          items: [for (final c in names.entries) (c.key, c.value)],
          newLabel: l10n.spaceRentalNewCustomer,
          onNew: read.hasValue ? add : null,
          onChanged: _choose,
        ),
      ),
    );
  }
}

/// Whether the project [editor] files has a lead to choose: the business has more than one active member, or the project
/// has a lead. When the members could not be read the field stands too, and says so.
bool projectLeadOffered(WidgetRef ref, ProjectEditorState editor) {
  final read = ref.watch(workspaceMembersProvider);
  return editor.lead != null ||
      editor.held?.lead != null ||
      read.hasError && !read.hasValue || // #4414 kept: the field itself says why, over the shared view
      _mayLead(read.value).length > 1;
}

/// Who of [members] may lead a project: the active ones, and no kiosk.
Iterable<Member> _mayLead(List<Member>? members) =>
    (members ?? const []).where((m) => m.status == MemberStatus.active && !m.isKiosk);

/// Who leads the project [editor] files: nobody, or one of the active members. A lead who has left stays shown by name.
class ProjectLeadField extends ConsumerWidget {
  const ProjectLeadField({super.key, required this.editor, required this.onChosen});

  final ProjectEditorState editor;

  /// Told after the choice is kept, to draw the form again.
  final VoidCallback onChosen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = ref.watch(workspaceMembersProvider);
    final names =
        ref.watch(memberNamesProvider).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value ??
        const {}; // empty-ok: a name that was not read is said to be missing
    final ids = {
      for (final m in _mayLead(read.value)) m.id,
      ?editor.held?.lead,
      ?editor.lead,
    };
    return _NamesRead(
      read: read,
      retryKey: const ValueKey('project-members-retry'),
      onRetry: () => ref.invalidate(workspaceMembersProvider),
      field: AppDropdownField<String?>(
        fieldKey: ProjectField.lead,
        label: l10n.projectsFieldLead,
        value: editor.lead,
        items: [
          (null, l10n.visibilityNobody),
          for (final id in ids) (id, customerNameText(l10n, names[id])),
        ],
        // recorder-key-exempt: the field is keyed where it is built
        onChanged: (id) {
          editor.lead = id;
          onChosen();
        },
      ),
    );
  }
}

/// The supplier of the entry [editor] files: one of the active ones, the one the event it logs holds, a new one, or nobody
/// for the person's own work.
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
    final read = ref.watch(projectSuppliersProvider(w));
    final names = offeredContacts({...?read.value}, held: editor.request.event?.supplier);
    final entries = editor.request.scope.book.entriesOf(editor.project);
    final nobody = editor.sold ? '' : null;
    return _NamesRead(
      read: read,
      retryKey: const ValueKey('project-suppliers-retry'),
      onRetry: () => ref.invalidate(suppliersProvider(w)),
      field: WithNewSupplier(
        workspaceId: w,
        onMade: _choose,
        builder: (add) => DropdownWithNew(
          fieldKey: ProjectField.supplier,
          label: l10n.projectsFieldSupplier,
          helper: read.isLoading && !read.hasValue ? l10n.projectsSuppliersLoading : null,
          value: names.containsKey(editor.supplier) ? editor.supplier : nobody,
          items: [
            if (editor.sold) ('', l10n.projectsOwnWork),
            for (final s in names.entries) (s.key, [s.value, ...partnerRoles(entries, s.key)].join(' · ')),
          ],
          newLabel: l10n.projectsNewSupplier,
          onNew: read.hasValue ? add : null,
          onChanged: _choose,
        ),
      ),
    );
  }
}

/// [field] over the names of [read], with the reason and Try again under it when they could not be read.
class _NamesRead extends StatelessWidget {
  const _NamesRead({required this.read, required this.field, required this.retryKey, required this.onRetry});

  final AsyncValue<Object> read;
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
