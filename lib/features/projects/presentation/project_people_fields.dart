// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The people of the projects editor: the customer of a project, who leads it, and who does an entry: a supplier or a
// member. Each field reads its names itself while the form is open, so a list that answers late fills, and one that could
// not be read says why with Try again; what was typed in the other fields stays.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/customer_name_text.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/dropdown_new_item.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart' show FormGap;
import '../../money/presentation/was_member_text.dart';
import '../../money/presentation/widgets/new_billing_customer.dart';
import '../../money/presentation/widgets/new_supplier.dart';
import '../../money/providers/billing_customer_providers.dart';
import '../../money/providers/supplier_providers.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project.dart';
import '../domain/project_rules.dart';
import '../providers/project_providers.dart' show projectWorkProvider;
import 'project_contacts.dart';
import 'project_editor_state.dart';
import 'project_worker_choice.dart';

/// The customer of the project [editor] files: one of the active ones, the one the project holds, or a new one.
class ProjectCustomerField extends ConsumerWidget {
  const ProjectCustomerField({super.key, required this.editor, required this.onChosen});

  final ProjectEditorState editor;

  /// Told after the choice is kept, to draw the form again.
  final VoidCallback onChosen;

  /// Keeps [id] as the project's customer.
  void _choose(String? id) {
    // who owes the VAT abroad was said for the customer before
    if (id != editor.customer) editor.placeVatReviewed = false;
    editor.customer = id;
    onChosen();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final w = editor.request.workspaceId;
    final read = ref.watch(projectCustomersProvider(w));
    final all = {...?read.value};
    final names = offeredContacts(all, held: editor.held?.customer);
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
          items: [
            for (final MapEntry(key: id, value: name) in names.entries)
              (id, nameWithWasMember(context, name, all[id]?.wasMember)),
          ],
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
      projectWorkers(read.value).length > 1;
}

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
      for (final m in projectWorkers(read.value)) m.id,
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

/// Who does the entry [editor] files, under [above] where the form has a field that decides it: a supplier, a member of the
/// business, or for a place on the team the choice of the two. Only what is asked now stands there.
class ProjectDoerFields extends ConsumerWidget {
  const ProjectDoerFields({super.key, required this.editor, required this.onChosen, this.above});

  final ProjectEditorState editor;

  /// Told after a choice is kept, to draw the form again.
  final VoidCallback onChosen;

  /// The field that stands first; null for none.
  final Widget? above;

  /// Keeps whether a member joins the team, not a supplier.
  void _choose(bool byMember) {
    editor.byMember = byMember;
    onChosen();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // a form opened beside no project learns from the one picked who is on it already
    if ((editor.request.scope.active, editor.project) case (null, final picked?)) {
      final work = ref.watch(projectWorkProvider((workspaceId: editor.request.workspaceId, project: picked))).settled;
      if (work != null) editor.book = editor.request.scope.book.withWork(work);
    }
    final offer = ProjectWorkerOffer(editor, ref.watch(projectPeopleProvider));
    final fields = [
      ?above,
      if (offer.sides)
        AppSegmentedChoice<bool>(
          key: const ValueKey('project-team-kind'),
          choices: [
            AppChoice(value: true, label: l10n.invoiceMemberLabel, key: const ValueKey('project-team-member')),
            AppChoice(value: false, label: l10n.purchaseOrderSupplier, key: const ValueKey('project-team-supplier')),
          ],
          selected: offer.byMember,
          onSelected: _choose,
        ),
      if (editor.supplied && !offer.byMember)
        ProjectSupplierField(key: const ValueKey('project-field-supplier'), editor: editor, onChosen: onChosen),
      if (offer.shown)
        ProjectWorkerField(key: const ValueKey('project-field-worker'), editor: editor, onChosen: onChosen),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, field) in fields.indexed) ...[if (i > 0) const FormGap(), field],
      ],
    );
  }
}

/// Which member does the entry [editor] files, or joins the team by it, as [ProjectWorkerOffer] offers them. Who has left
/// stays shown by name.
class ProjectWorkerField extends ConsumerWidget {
  const ProjectWorkerField({super.key, required this.editor, required this.onChosen});

  final ProjectEditorState editor;

  /// Told after the choice is kept, to draw the form again.
  final VoidCallback onChosen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final offer = ProjectWorkerOffer(editor, ref.watch(projectPeopleProvider));
    final names =
        ref.watch(memberNamesProvider).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value ??
        const {}; // empty-ok: a name that was not read is said to be missing
    return _NamesRead(
      read: offer.read,
      retryKey: const ValueKey('project-members-retry'),
      onRetry: () => ref.invalidate(workspaceMembersProvider),
      field: AppDropdownField<ProjectDoer>(
        fieldKey: ProjectField.worker,
        label: editor.kind == ProjectKind.partner ? l10n.invoiceMemberLabel : l10n.projectsFieldWorker,
        value: offer.doer,
        items: [
          for (final doer in offer.offered)
            (doer, doer.member == null ? l10n.visibilityNobody : customerNameText(l10n, names[doer.member])),
        ],
        // recorder-key-exempt: the field is keyed where it is built
        onChanged: (doer) {
          editor.doer = doer;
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
    final entries = editor.book.entriesOf(editor.project);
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
