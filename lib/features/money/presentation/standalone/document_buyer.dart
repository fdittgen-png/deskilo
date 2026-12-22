// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The buyer as a document will name it: name, address and VAT number, with the
// way to the record they come from. Stands under the customer field and on the
// checked invoice.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/jurisdiction/installed_postal_layouts.dart' show addressLineOf;
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/feature_sheets.dart' show openMemberProfile;
import '../../../../core/privacy/recording_privacy.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../domain/billing_customer.dart';
import '../../domain/document_customers.dart';
import '../../providers/billing_customer_names.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/money_providers.dart' show memberLabelsProvider;
import '../../providers/money_workspace_seam.dart';
import '../customer_name_text.dart';
import '../widgets/billing_customer_opener.dart';

/// The billing customers of a workspace as a document reads them, one-time ones too; none for whoever may not.
AsyncValue<List<BillingParty>> documentParties(WidgetRef ref, String workspaceId) =>
    ref.watch(billingCustomersReadableProvider)
    ? ref.watch(billingCustomersWithOneTimeProvider(workspaceId))
    : const AsyncData([]);

/// Who can be chosen for a document made out to [chosen], from the [parties] read.
DocumentCustomers documentCustomers(WidgetRef ref, List<BillingParty> parties, String? chosen) {
  final recording = ref.watch(recordingPrivacyProvider);
  final members = switch (ref.watch(workspaceMembersProvider)) {
    AsyncData(:final value) => value,
    // while the members are not read nobody is left out: the server refuses whom it cannot bill
    _ => const <Member>[],
  };
  return DocumentCustomers.of(
    parties: parties,
    names: ref.watch(memberLabelsProvider),
    notBillable: {
      for (final m in members)
        if (m.isKiosk || (m.status != MemberStatus.active && m.status != MemberStatus.paused)) m.id,
    },
    chosen: chosen,
    nameOf: (p) => recording ? recordingName(p.subjectId, p.displayName) : p.displayName,
  );
}

/// Opens the record [customer] is billed from: its billing record for whoever may change it, else the member's
/// profile. True when a billing record was saved.
Future<bool> openDocumentCustomer(
  BuildContext context,
  WidgetRef ref, {
  required String workspaceId,
  required DocumentCustomer customer,
}) async {
  final party = customer.party;
  if (party != null && ref.read(mayManageBillingCustomersProvider)) {
    return await openBillingCustomerEditor(context, ref, workspaceId: workspaceId, existing: party) != null;
  }
  await openMemberProfile(context, ref, memberId: customer.id);
  return false;
}

/// Name, address and VAT number of the buyer [subjectId], and "Change".
class DocumentBuyer extends ConsumerWidget {
  const DocumentBuyer({
    super.key,
    required this.keyPrefix,
    required this.workspaceId,
    required this.subjectId,
    required this.onChanged,
    this.locked = false,
  });

  /// The prefix of the keys: `<prefix>-buyer-name`, `-buyer-address`, `-buyer-vat`, `-buyer-change`.
  final String keyPrefix;
  final String workspaceId;
  final String subjectId;
  final bool locked;

  /// Called once the record was saved: what was checked with the old one no longer holds.
  final VoidCallback onChanged;

  /// The address and the VAT number of a member billed from its own identity: the one the business keeps for a member
  /// without an account, else the profile's, as far as the person may read it.
  ({String address, String vatId}) _ofMember(WidgetRef ref) {
    final member = switch (ref.watch(workspaceMembersProvider)) {
      AsyncData(:final value) => value.where((m) => m.id == subjectId).firstOrNull,
      _ => null,
    };
    if (member == null) return (address: '', vatId: '');
    final identity = member.userId.isEmpty
        ? member.managedIdentity
        : switch (ref.watch(memberProfilesProvider)) {
            AsyncData(:final value) => value[member.userId]?.identity,
            _ => null,
          };
    if (identity == null) return (address: '', vatId: '');
    return (
      address: addressLineOf(
        street: identity.street,
        postalCode: identity.postalCode,
        city: identity.city,
        country: identity.countryCode,
        region: identity.subdivision,
      ),
      vatId: identity.vatId.trim(),
    );
  }

  /// The address and the VAT number of a billing record.
  static ({String address, String vatId}) _ofParty(BillingPartyDraft d) => (
    address: addressLineOf(
      street: d.street,
      postalCode: d.postalCode,
      city: d.city,
      country: d.countryCode,
      region: d.subdivision,
    ),
    vatId: d.vatId.trim(),
  );

  /// Whether "Change" leads anywhere for this person: a billing record needs the right to manage it.
  static bool _opens(WidgetRef ref, DocumentCustomer buyer) =>
      buyer.party == null || !buyer.party!.isCustomerOnly || ref.watch(mayManageBillingCustomersProvider);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = documentParties(ref, workspaceId);
    final buyer = documentCustomers(ref, read.hasValue ? read.requireValue : const [], subjectId).chosen!;
    final party = buyer.party;
    // while the records are read, or could not be, nothing is said to be missing
    final known = read.hasValue && !ref.watch(recordingPrivacyProvider);
    final facts = party == null ? _ofMember(ref) : _ofParty(party.draft);
    final small = Theme.of(context).textTheme.bodyMedium;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (buyer.name.isNotEmpty || known)
                Text(
                  customerNameText(l10n, buyer.name),
                  key: ValueKey('$keyPrefix-buyer-name'),
                  style: Theme.of(context).textTheme.titleSmall?.strong,
                ),
              if (known && (facts.address.isNotEmpty || party != null))
                Text(
                  facts.address.isEmpty ? l10n.documentBuyerNoAddress : facts.address,
                  key: ValueKey('$keyPrefix-buyer-address'),
                  style: small,
                ),
              if (known && facts.vatId.isNotEmpty)
                Text(
                  '${l10n.billingCustomerVatId}: ${facts.vatId}',
                  key: ValueKey('$keyPrefix-buyer-vat'),
                  style: small,
                ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        if (_opens(ref, buyer))
          TextButton(
            key: ValueKey('$keyPrefix-buyer-change'),
            onPressed: locked
                ? null
                : () async {
                    final saved = await openDocumentCustomer(context, ref, workspaceId: workspaceId, customer: buyer);
                    if (saved && context.mounted) onChanged();
                  },
            child: Text(l10n.documentBuyerChange),
          ),
      ],
    );
  }
}
