// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The record of one billing customer, read by everyone the page admits: who
// it is, where, its tax numbers, how to reach it and the business it is linked
// to. Who manages the customers also has the doors to edit it, to its link and
// to its account access. Beside the table it carries its own way to close; as
// a page of its own, the bar above it leads back.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/billing_customer.dart';
import '../../domain/billing_party_link.dart';
import '../../providers/billing_customer_providers.dart';
import 'billing_access_dialog.dart';
import 'billing_customers_table.dart';
import 'billing_party_link_dialog.dart';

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final d = customer.draft;
    final id = customer.subjectId;
    return ListView(
      key: ValueKey('billing-customer-record-$id'),
      padding: AppSpacing.mdAll,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                customer.displayName,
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
        if (canManage)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const ValueKey('billing-customer-edit'),
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined),
              label: Text(l10n.taskWizardEdit),
            ),
          ),
        _Section(
          title: l10n.billingCustomerIdentity,
          fields: [
            (l10n.billingCustomerCompany, d.company),
            (l10n.billingCustomerCourtesy, d.courtesy),
            (l10n.personalInfoFirstName, d.firstName),
            (l10n.billingCustomerLastName, d.lastName),
            (l10n.billingCustomerCapacity, billingCapacityWord(l10n, customer)),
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
        // #4168 — the link to the business the customer is.
        _Section(
          title: l10n.billingCustomerLinkSection,
          children: [
            _linkState(context),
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
        // #4164 B2 — the customer's own account access: its grants are read
        // by who manages the customers only.
        if (canManage)
          _Section(
            title: l10n.billingAccessAction,
            children: [
              Text(l10n.billingAccessIntro),
              _door(
                key: ValueKey('billing-customer-access-$id'),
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
          ),
      ],
    );
  }

  /// Where the link stands and since when, or that there is none.
  Widget _linkState(BuildContext context) {
    final l10n = context.l10n;
    final live = link;
    if (live == null) return Text(l10n.billingCustomerLinkNone);
    final dates = personalFormatOf(context).dates(DateShape.date);
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        billingLinkChip(l10n, live.state),
        Text(l10n.businessLinkAskedOn(dates.format(live.requestedAt))),
      ],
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
