// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The billing customers as a table at the desk -- name, city, country, VAT
// number, invoice e-mail, how the customer is billed and the link to the
// business it is -- and a two-line card per customer on a phone. Typing filters
// on the name, the city, the e-mail, the VAT number and the country code; a chip
// per customer group in use keeps the customers of that group.
// Opening a customer is the page's: the table only says which one.
import 'package:flutter/material.dart';

import '../../../../core/i18n/country_names.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/from_file_page.dart';
import '../../../../core/parties/customer_capacity.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/from_file_button.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/billing_customer.dart';
import '../../domain/billing_party_link.dart';
import '../customer_name_text.dart';
import '../was_member_text.dart';
import 'billing_party_link_texts.dart';

/// How a customer is billed, in words; empty where it was not stated.
String billingCapacityWord(AppLocalizations l10n, BillingParty customer) =>
    switch (CustomerCapacity.fromWire(customer.capacity)) {
      CustomerCapacity.business => l10n.billingCustomerBusiness,
      CustomerCapacity.consumer => l10n.billingCustomerConsumer,
      null => '',
    };

/// The country of a customer by its name; empty where none is given.
String billingCountryName(AppLocalizations l10n, BillingParty customer) =>
    switch (customer.draft.countryCode) {
      '' => '',
      final code => localizedCountryName(l10n, code),
    };

/// Where a customer's link to its business stands, on its tint, in the column "Linked business".
StatusChip _linkChip(
  AppLocalizations l10n,
  BillingPartyLinkState state, {
  Key? key,
}) {
  return StatusChip(
    key: key,
    label: billingPartyLinkStateText(l10n, state),
    tone: state == BillingPartyLinkState.confirmed ? StatusTone.ok : StatusTone.info,
  );
}

/// The customers as a table, cards on a phone. [links] holds where the live
/// link of a customer stands, by the customer's id.
class BillingCustomersTable extends StatelessWidget {
  const BillingCustomersTable({
    required this.customers,
    required this.links,
    required this.onOpen,
    this.canAdd = true,
    super.key,
  });

  /// #4642 -- whether the person may add a customer: the empty list asks only them to.
  final bool canAdd;

  final List<BillingParty> customers;
  final Map<String, BillingPartyLinkState> links;
  final ValueChanged<String> onOpen;

  /// One chip per group a listed customer is in, by name; none for a business that sorts its customers into no group.
  List<RecordChip<BillingParty>> _groupChips() {
    final groups = {for (final p in customers) ?p.group?.id: ?p.group}.values.toList()
      ..sort((a, b) => compareNames(a.name, b.name));
    return [
      for (final g in groups) RecordChip(id: 'group-${g.id}', label: g.name, keeps: (p) => p.group?.id == g.id),
    ];
  }

  /// The key of a customer marked as a verified business; none otherwise.
  Key? _verifiedKey(BillingParty p) =>
      links[p.subjectId] == BillingPartyLinkState.confirmed
      ? ValueKey('billing-customer-verified-${p.subjectId}')
      : null;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return RecordsTable<BillingParty>(
      tableId: 'billing-customers',
      rows: customers,
      keyOf: (p) => p.subjectId,
      filterKey: const ValueKey('billing-customers-search'),
      filterHint: l10n.billingCustomersSearch,
      searchText: (p) => [
        p.displayName,
        p.draft.city,
        p.draft.email,
        p.draft.vatId,
        p.draft.countryCode,
      ].join(' '),
      onOpen: (p) => onOpen(p.subjectId),
      chips: _groupChips(),
      empty: EmptyOrFromFile(
        FromFile.customers,
        says: EmptyState(
          key: const ValueKey('billing-customers-empty'),
          icon: Icons.storefront_outlined,
          title: canAdd ? l10n.billingCustomersEmpty : l10n.billingCustomersEmptyReader,
          subtitle: canAdd ? l10n.billingCustomersNoAccount : null,
        ),
      ),
      columns: _columns(l10n),
      cardBuilder: _card,
    );
  }

  /// The card says who, where, how it is billed and whether its business
  /// confirmed the link.
  Widget _card(BuildContext context, BillingParty p) {
    final l10n = context.l10n;
    final d = p.draft;
    final line = [
      [d.postalCode, d.city].where((s) => s.isNotEmpty).join(' '),
      d.countryCode,
      billingCapacityWord(l10n, p),
      ?p.group?.name,
      if (_verifiedKey(p) != null) l10n.linkedBusinessTitle,
      ..._marks(context, p).map((m) => m.label),
    ].where((s) => s.isNotEmpty).join(' · ');
    return ListTile(
      key: ValueKey('billing-customer-row-${p.subjectId}'),
      title: Text(billingPartyNameText(l10n, p)),
      subtitle: line.isEmpty ? null : Text(line, key: _verifiedKey(p)),
      trailing: const Icon(Icons.chevron_right),
    );
  }

  /// #4642 -- a member who chose a billing identity, and an archived customer, are told apart from the rest, and so is who left.
  List<StatusChip> _marks(BuildContext context, BillingParty p) => [
    if (wasMemberText(context, p.wasMember) case final was?)
      StatusChip(key: ValueKey('billing-customer-was-member-${p.subjectId}'), label: was, tone: StatusTone.neutral),
    if (!p.isCustomer)
      StatusChip(
        key: ValueKey('billing-customer-member-${p.subjectId}'),
        label: context.l10n.billingCustomerMemberMark,
        tone: StatusTone.info,
      ),
    if (p.archived)
      StatusChip(
        key: ValueKey('billing-customer-archived-${p.subjectId}'),
        label: context.l10n.billingCustomerArchivedMark,
        tone: StatusTone.neutral,
      ),
  ];

  List<RecordColumn<BillingParty>> _columns(AppLocalizations l10n) => [
    RecordColumn(
      id: 'name',
      label: l10n.suppliersFieldName,
      flex: 4,
      hideable: false,
      sortKey: (p) => p.displayName.toLowerCase(),
      cell: (context, p) => Row(
        children: [
          Flexible(
            flex: 2,
            child: Text(
              billingPartyNameText(l10n, p),
              key: ValueKey('billing-customer-row-${p.subjectId}'),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // a narrow column shortens the marks before it hides the name
          for (final m in _marks(context, p)) ...[const SizedBox(width: AppSpacing.xs), Flexible(child: m)],
        ],
      ),
    ),
    RecordColumn(
      id: 'city',
      label: l10n.billingCustomerCity,
      flex: 3,
      staysBeside: false,
      sortKey: (p) => p.draft.city.toLowerCase(),
      cell: (_, p) => Text(p.draft.city, overflow: TextOverflow.ellipsis),
    ),
    RecordColumn(
      id: 'country',
      label: l10n.workspaceCountryLabel,
      flex: 2,
      staysBeside: false,
      shownFrom: WindowClass.expanded,
      sortKey: (p) => billingCountryName(l10n, p),
      cell: (_, p) =>
          Text(billingCountryName(l10n, p), overflow: TextOverflow.ellipsis),
    ),
    RecordColumn(
      id: 'vat',
      label: l10n.billingCustomerVatId,
      flex: 3,
      staysBeside: false,
      shownFrom: WindowClass.expanded,
      // a number is read whole: the column gives way before it is broken
      sample: 'NL123456789B01',
      cell: (_, p) => Text(p.draft.vatId),
    ),
    RecordColumn(
      id: 'email',
      label: l10n.billingCustomerEmail,
      flex: 4,
      staysBeside: false,
      shownFrom: WindowClass.expanded,
      cell: (_, p) => Text(p.draft.email, overflow: TextOverflow.ellipsis),
    ),
    RecordColumn(
      id: 'capacity',
      label: l10n.billingCustomerCapacity,
      flex: 3,
      sortKey: (p) => billingCapacityWord(l10n, p),
      cell: (_, p) => Text(billingCapacityWord(l10n, p)),
    ),
    RecordColumn(
      id: 'link',
      label: l10n.linkedBusinessTitle,
      flex: 3,
      staysBeside: false,
      cell: (_, p) => switch (links[p.subjectId]) {
        final state? => Align(
          alignment: AlignmentDirectional.centerStart,
          child: _linkChip(l10n, state, key: _verifiedKey(p)),
        ),
        null => const SizedBox.shrink(),
      },
    ),
  ];
}
