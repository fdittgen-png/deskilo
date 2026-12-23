// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The other addresses of one customer, in its record: each with its label, who
// takes the goods and where, the default for a delivery marked, an archived one
// said so. Whoever manages the customers adds one, changes one, archives one or
// takes it back.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/country_names.dart';
import '../../../../core/jurisdiction/installed_postal_layouts.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/customer_address.dart';
import '../../providers/customer_address_providers.dart';
import '../../providers/customer_contact_providers.dart' show CustomerKey;
import '../../providers/recorded_billing_customers.dart';
import 'customer_address_sheet.dart';

/// The addresses of [customer]; with [canManage] the doors to add, change and archive them.
class CustomerAddressesSection extends ConsumerWidget {
  const CustomerAddressesSection({required this.customer, required this.canManage, super.key});

  final CustomerKey customer;
  final bool canManage;

  /// Archives [address] or takes it back; the list is read again either way.
  Future<void> _archive(BuildContext context, WidgetRef ref, CustomerAddress address) async {
    final problem = await ref
        .read(customerAddressCommandsProvider)
        .setArchived(customer.workspaceId, address, archived: !address.archived);
    if (!context.mounted) return;
    ref.invalidate(customerAddressesProvider(customer));
    if (problem != null) AppSnack.error(context, customerAddressProblemText(context.l10n, problem));
  }

  /// The lines of [address] under its label, as its country writes them, then its marks.
  static List<String> _lines(AppLocalizations l10n, CustomerAddress address) {
    final d = address.draft;
    return [
      d.recipient,
      d.street,
      ...postalLayoutOf(d.countryCode).render(postalCode: d.postalCode, city: d.city, region: d.subdivision),
      if (d.countryCode.isNotEmpty) localizedCountryName(l10n, d.countryCode),
      d.phone,
      d.note,
      if (d.defaultForDelivery) l10n.customerAddressDefault,
      if (address.archived) l10n.billingCustomerArchivedMark,
    ].where((line) => line.isNotEmpty).toList();
  }

  /// One address; with [canManage] its editor and its archive.
  Widget _tile(BuildContext context, WidgetRef ref, CustomerAddress read) {
    final l10n = context.l10n;
    final address = ref.watch(recordingPrivacyProvider) ? recordingCustomerAddress(read) : read;
    return ListTile(
      key: ValueKey('customer-address-${address.id}'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(address.draft.defaultForDelivery ? Icons.star_outline : Icons.place_outlined),
      title: Text(address.draft.label),
      subtitle: Text(_lines(l10n, address).join('\n')),
      onTap: canManage ? () => showCustomerAddressSheet(context, customer: customer, address: address) : null,
      trailing: canManage
          ? TextButton(
              key: ValueKey('customer-address-archive-${address.id}'),
              onPressed: () => _archive(context, ref, address),
              child: Text(address.archived ? l10n.billingCustomerUnarchive : l10n.billingCustomerArchive),
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Column(
      key: const ValueKey('customer-addresses'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        Text(l10n.customerAddressesTitle, style: Theme.of(context).textTheme.titleSmall),
        const FormGap.small(),
        AsyncReadBody<List<CustomerAddress>>.part(
          value: ref.watch(customerAddressesProvider(customer)),
          retryKey: const ValueKey('customer-addresses-retry'),
          onRetry: () => ref.invalidate(customerAddressesProvider(customer)),
          data: (addresses) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (addresses.isEmpty) Text(l10n.customerAddressesNone, key: const ValueKey('customer-addresses-none')),
              for (final address in addresses) _tile(context, ref, address),
            ],
          ),
        ),
        if (canManage)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('customer-address-add'),
              onPressed: () => showCustomerAddressSheet(context, customer: customer),
              icon: const Icon(Icons.add),
              label: Text(l10n.customerAddressAdd),
            ),
          ),
      ],
    );
  }
}
