// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The buyer as a document will name it: name, address and VAT number, with the
// way to the record they come from. Stands under the customer field and on the
// checked invoice.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/jurisdiction/installed_postal_layouts.dart' show addressLineOf;
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_privacy.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../domain/billing_customer.dart';
import '../../domain/document_customers.dart';
import '../../providers/billing_customer_names.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/buyer_identity_provider.dart';
import '../../providers/money_providers.dart' show memberLabelsProvider;
import '../../providers/money_workspace_seam.dart';
import '../customer_name_text.dart';
import '../widgets/billing_customer_opener.dart';

/// The billing customers of a workspace as a document reads them, one-time ones too; none for whoever may not.
AsyncValue<List<BillingParty>> documentParties(WidgetRef ref, String workspaceId) =>
    ref.watch(billingCustomersReadableProvider)
    ? partiesForForm(
        ref.watch(billingCustomersWithOneTimeProvider(workspaceId)),
        filming: ref.watch(recordingPrivacyProvider),
      )
    : const AsyncData([]);

/// The ids of everybody a new document of [workspaceId] can be made out to; null before the customers and the members were
/// read.
Set<String>? offeredCustomerIds(WidgetRef ref, String workspaceId) {
  final read = documentParties(ref, workspaceId);
  final members = ref.watch(workspaceMembersProvider);
  if (!read.hasValue || (members.isLoading && !members.hasValue)) return null;
  final people = documentCustomers(ref, read.requireValue, null);
  return {for (final c in people.customers) c.id, for (final m in people.members) m.id};
}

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
      ...members.joinedRecords.into.keys,
      // they are offered from their billing records, among the customers
      for (final m in members.onlyCustomers) m.id,
    },
    chosen: chosen,
    // while recording, name and town are those of the same invented person
    shownOf: (p) => recording
        ? (name: recordingName(p.subjectId, p.displayName), town: recordingTown(p.subjectId, p.draft.city))
        : (name: p.displayName, town: p.draft.city),
  );
}

/// The name the customer or member [subjectId] is shown under wherever they are chosen; the words for a missing one where
/// the business has none.
String documentCustomerShownName(WidgetRef ref, String workspaceId, String subjectId) {
  final read = documentParties(ref, workspaceId);
  final parties = read.hasValue ? read.requireValue : const <BillingParty>[];
  return customerNameText(ref.context.l10n, documentCustomers(ref, parties, subjectId).chosen!.name);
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
  static bool _opens(WidgetRef ref, BillingParty? party) =>
      party == null || !party.isCustomer || ref.watch(mayManageBillingCustomersProvider);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = documentParties(ref, workspaceId);
    final people = documentCustomers(ref, read.hasValue ? read.requireValue : const [], subjectId);
    final buyer = people.chosen!;
    final party = people.chosenParty;
    // while the records are read, or could not be, nothing is said to be missing
    final known = (party != null || !read.isLoading) && read.hasValue && !ref.watch(recordingPrivacyProvider);
    final identity = party == null ? ref.watch(buyerIdentityProvider(subjectId)) : null;
    final facts = switch (identity) {
      AsyncData(:final value?) => value,
      _ => party == null ? (address: '', vatId: '') : _ofParty(party.draft),
    };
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
              if (identity != null && identity.hasError)
                ReadFailureBanner(
                  error: identity.error!,
                  onRetry: () => ref.invalidate(buyerIdentityProvider(subjectId)),
                ),
              if (known && facts.vatId.isNotEmpty)
                Text(
                  l10n.labelWithValue(l10n.billingCustomerVatId, facts.vatId),
                  key: ValueKey('$keyPrefix-buyer-vat'),
                  style: small,
                ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        if (_opens(ref, party))
          TextButton(
            key: ValueKey('$keyPrefix-buyer-change'),
            onPressed: locked
                ? null
                : () async {
                    final saved = await BillingCustomerFlow(
                      ref,
                      workspaceId: workspaceId,
                    ).openRecord(context, subjectId: subjectId, party: party);
                    if (saved && context.mounted) onChanged();
                  },
            child: Text(l10n.documentBuyerChange),
          ),
      ],
    );
  }
}
