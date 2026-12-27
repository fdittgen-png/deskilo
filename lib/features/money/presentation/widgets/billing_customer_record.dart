// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The record of one billing customer, read by everyone the page admits: who
// it is, where, its other addresses, its tax numbers, how to reach it, the persons known there,
// the business it is linked to and the supplier it also is. Who manages the customers also has the doors to edit it, to its link and
// to its account access. Beside the table it carries its own way to close; as
// a page of its own, the bar above it leads back.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/feature_sheets.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/billing_customer.dart';
import '../../domain/billing_party_link.dart';
import '../../domain/linked_details.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/customer_item_code_providers.dart' show customerCodesReadableProvider;
import '../customer_codes/customer_codes_section.dart';
import '../customer_name_text.dart';
import '../screens/money_view_data.dart';
import '../was_member_text.dart';
import 'billing_access_dialog.dart';
import 'billing_customer_sheet.dart' show billingCustomerProblemText;
import 'billing_customers_table.dart';
import 'billing_party_link_dialog.dart';
import 'billing_party_link_texts.dart';
import 'customer_addresses_section.dart';
import 'customer_becomes_member.dart';
import 'customer_contacts_section.dart';
import 'customer_figures_section.dart';
import 'held_classes_card.dart';
import 'linked_business_details.dart';
import 'linked_business_write.dart';
import 'supplier_party_member_card.dart';

/// A line of a section: what it is and its value.
typedef _Field = (String label, String value);

/// The record of [customer]. [link] is its live link to the business it is,
/// if any; [onClose] is set when the record stands beside the table.
class BillingCustomerRecord extends ConsumerWidget {
  const BillingCustomerRecord({
    required this.workspaceId,
    required this.customer,
    required this.link,
    required this.canManage,
    required this.onEdit,
    this.onClose,
    super.key,
  });

  final String workspaceId;
  final BillingParty customer;
  final BillingPartyLink? link;

  /// Whether the person may edit the customer, its link and its access.
  final bool canManage;
  final VoidCallback onEdit;
  final VoidCallback? onClose;

  /// Archives the customer ([archived] true) after asking, or takes it back; the list is read again either way.
  Future<void> _archive(BuildContext context, WidgetRef ref, bool archived) async {
    final l10n = context.l10n;
    if (archived) {
      final sure = await showAppDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.billingCustomerArchive),
          content: Text(l10n.billingCustomerArchiveAsk(customer.displayName)),
          actions: [
            TextButton(
              key: const ValueKey('billing-customer-archive-keep'),
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.commonCancel),
            ),
            FilledButton(
              key: const ValueKey('billing-customer-archive-confirm'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.billingCustomerArchive),
            ),
          ],
        ),
      );
      if (sure != true || !context.mounted) return;
    }
    final outcome = await ref.read(billingCustomerCommandProvider).archive(workspaceId, customer, archived: archived);
    if (!context.mounted) return;
    ref.invalidate(billingCustomersProvider(workspaceId));
    if (billingCustomerProblemText(l10n, outcome) case final problem?) AppSnack.error(context, problem);
  }

  /// Saves the details [taken] from the linked business in the customer, at the revision it was read; the list is read
  /// again either way.
  Future<String?> _useTheirs(BuildContext context, WidgetRef ref, List<DetailDifference> taken) async {
    final l10n = context.l10n;
    final outcome = await ref
        .read(billingCustomerCommandProvider)
        .save(workspaceId, customer, customerWithTheirs(customer, taken), capacity: customer.capacity);
    if (context.mounted) ref.invalidate(billingCustomersProvider(workspaceId));
    return billingCustomerProblemText(l10n, outcome);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final d = customer.draft;
    final id = customer.subjectId;
    // what is kept under the customer is read, not changed, while its people are invented ones
    final mayChange = canManage && !ref.watch(recordingPrivacyProvider);
    return ListView(
      key: ValueKey('billing-customer-record-$id'),
      padding: AppSpacing.mdAll,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                billingPartyNameText(l10n, customer),
                key: const ValueKey('billing-customer-title'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            if (onClose case final close?)
              CloseButton(
                key: const ValueKey('billing-customer-close'),
                onPressed: close,
              ),
          ],
        ),
        // #4642 -- an archived customer says so first
        if (customer.archived)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Text(l10n.billingCustomerArchivedNote, key: const ValueKey('billing-customer-archived-note')),
          ),
        if (wasMemberText(context, customer.wasMember) case final was?)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Text(was, key: const ValueKey('billing-customer-was-member')),
          ),
        if (!customer.isCustomer) CustomerIsMemberNote(memberId: id),
        if (canManage) _actions(context, ref, mayChange: mayChange),
        CustomerFiguresSection(workspaceId: workspaceId, customer: customer),
        _Section(
          title: l10n.billingCustomerIdentity,
          fields: [
            (l10n.billingCustomerCompany, d.company),
            (l10n.billingCustomerCourtesy, d.courtesy),
            (l10n.personalInfoFirstName, d.firstName),
            (l10n.billingCustomerLastName, d.lastName),
            (l10n.billingCustomerCapacity, billingCapacityWord(l10n, customer)),
            (l10n.billingCustomerGroup, customer.group?.name ?? ''),
          ],
        ),
        _Section(
          title: l10n.addressTitle,
          fields: [
            (l10n.billingCustomerStreet, d.street),
            (l10n.personalInfoPostalCode, d.postalCode),
            (l10n.billingCustomerCity, d.city),
            (l10n.addressRegionRegion, d.subdivision),
            (l10n.workspaceCountryLabel, billingCountryName(l10n, customer)),
          ],
        ),
        // the server keeps other addresses with the billing record, also once the customer is a member
        if (customer.keepsRecord)
          CustomerAddressesSection(customer: (workspaceId: workspaceId, subjectId: id), canManage: mayChange),
        _Section(
          title: l10n.suppliersSectionTax,
          fields: [
            (l10n.billingCustomerVatId, d.vatId),
            (l10n.billingCustomerLegalId, d.legalId),
          ],
        ),
        _Section(
          title: l10n.suppliersFieldContact,
          fields: [
            (l10n.billingCustomerEmail, d.email),
            (l10n.billingCustomerPhone, d.phone),
          ],
        ),
        // the persons known at the customer: only an order names one, so they are kept while sales orders are on
        if (MoneyViewData.gates(ref).salesOrdersOn)
          CustomerContactsSection(workspaceId: workspaceId, subjectId: id, canManage: mayChange),
        // #4168 — the link to the business the customer is.
        _Section(
          title: l10n.linkedBusinessTitle,
          children: [
            _linkState(context, ref),
            if (link case BillingPartyLink(state: BillingPartyLinkState.confirmed, :final id))
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: LinkedBusinessDetails(
                  key: ValueKey('linked-business-$id'),
                  linkId: id,
                  mine: customerDetails(customer),
                  region: d.subdivision,
                  onUse: mayChange ? (taken) => _useTheirs(context, ref, taken) : null,
                ),
              ),
            LinkedWriteButton(party: (workspaceId: workspaceId, kind: NewLinkedRecordKind.customer, recordId: id)),
            if (canManage)
              _door(
                key: ValueKey('billing-customer-link-$id'),
                icon: Icons.link_outlined,
                label: l10n.billingCustomerManage,
                onPressed: () => showBillingPartyLinkDialog(
                  context,
                  workspaceId: workspaceId,
                  customer: customer,
                ),
              ),
          ],
        ),
        // the supplier the customer also is: drawn only for who may open suppliers, so no heading stands over nothing
        SupplierRoleTile(workspaceId: workspaceId, memberId: id, customer: customer),
        // a list that grows: below what is known of the customer itself, so that it pushes none of it away
        if (customer.keepsRecord && ref.watch(customerCodesReadableProvider))
          CustomerCodesSection(
            owner: (workspaceId: workspaceId, customerId: id, itemId: null),
            takesNew: !customer.archived,
          ),
        // #4182 -- the customer's client records, for whoever may read them; the server decides the customer
        if (ref.watch(clientRecordsOfferedProvider))
          _Section(
            title: l10n.featureClientRecordsTitle,
            children: [
              _door(
                key: ValueKey('billing-customer-client-records-$id'),
                icon: Icons.folder_shared_outlined,
                label: l10n.clientRecordsOpen,
                onPressed: () => openClientRecords(context, ref, workspaceId: workspaceId, memberId: id),
              ),
            ],
          ),
        // #4690 step 4 -- the classes this business's people taught for the customer, when it shares them
        if (link case BillingPartyLink(state: BillingPartyLinkState.confirmed, :final targetWorkspaceId))
          HeldClassesCard(workspaceId: workspaceId, hostWorkspaceId: targetWorkspaceId),
        // #4164 B2 — the customer's own account access: its grants are read
        // by who manages the customers only.
        if (canManage) _access(context, ref),
      ],
    );
  }

  /// The customer's own account access, and the task that grants or ends it.
  Widget _access(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return _Section(
      title: l10n.billingAccessAction,
      children: [
        Text(l10n.billingAccessIntro),
        _door(
          key: ValueKey('billing-customer-access-${customer.subjectId}'),
          icon: Icons.key_outlined,
          label: l10n.billingCustomerManage,
          onPressed: () => showBillingAccessDialog(
            context,
            commands: ref.read(billingAccessCommandProvider),
            workspaceId: workspaceId,
            customer: customer,
            now: ref.read(clockProvider).now,
          ),
        ),
      ],
    );
  }

  /// What who manages the customers does to this one: edit it, make it a member while [mayChange], and archive it or take
  /// it back.
  Widget _actions(BuildContext context, WidgetRef ref, {required bool mayChange}) {
    final l10n = context.l10n;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        OutlinedButton.icon(
          key: const ValueKey('billing-customer-edit'),
          onPressed: onEdit,
          icon: const Icon(Icons.edit_outlined),
          label: Text(l10n.taskWizardEdit),
        ),
        if (mayChange && customer.isCustomerOnly && !customer.archived && MoneyViewData.mayMakeMembers(ref))
          MakeMemberButton(workspaceId: workspaceId, customer: customer, onEdit: onEdit),
        // #4642 -- a customer added by mistake is archived, never deleted; a member's identity is not
        if (customer.isCustomerOnly || customer.formerMember)
          OutlinedButton.icon(
            key: const ValueKey('billing-customer-archive'),
            onPressed: () => _archive(context, ref, !customer.archived),
            icon: Icon(customer.archived ? Icons.unarchive_outlined : Icons.archive_outlined),
            label: Text(customer.archived ? l10n.billingCustomerUnarchive : l10n.billingCustomerArchive),
          ),
      ],
    );
  }

  /// Where the link stands and since when, or that there is none.
  Widget _linkState(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final live = link;
    if (live == null) return Text(l10n.billingCustomerLinkNone);
    return Text(
      liveLinkText(
        l10n,
        personalFormatOf(context).dates(DateShape.date).format,
        state: live.state,
        business: filmedName(ref, customer.subjectId, live.business),
        requestedAt: live.requestedAt,
        decidedAt: live.decidedAt,
      ),
      key: const ValueKey('billing-customer-link-state'),
    );
  }

  /// A door of a section: it opens the task that section is about.
  Widget _door({
    required Key key,
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: OutlinedButton.icon(
        key: key,
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label),
      ),
    ),
  );
}

/// A named group of the record: its [fields] that hold a value, each under
/// what it is, then its [children]. A group with nothing in it says so.
class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    this.fields = const [],
    this.children = const [],
  });

  final String title;
  final List<_Field> fields;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final held = [
      for (final field in fields)
        if (field.$2.isNotEmpty) field,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FormGap(),
        Text(title, style: theme.textTheme.titleSmall),
        const FormGap.small(),
        if (held.isEmpty && children.isEmpty)
          Text(context.l10n.billingCustomerUnstated, style: muted),
        for (final (label, value) in held)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: muted),
                Text(value),
              ],
            ),
          ),
        ...children,
      ],
    );
  }
}
