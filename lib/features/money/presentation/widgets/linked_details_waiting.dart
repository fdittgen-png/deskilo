// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On a document for a linked business whose record has the name and no address: the business has agreed and states its
// details, but nobody has taken them over, so the document would go out with the name alone. Said before it is issued, with
// the details and the button that takes them.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/providers/workspace_providers.dart' show myPermissionsProvider;
import '../../domain/billing_customer.dart';
import '../../domain/billing_party_link.dart';
import '../../domain/linked_details.dart';
import '../../providers/billing_customer_providers.dart';
import 'billing_customer_sheet.dart' show billingCustomerProblemText;
import 'linked_business_details.dart';

/// Saves the details [taken] from the linked business in [customer], at the revision it was read; the list is read again
/// either way. Answers the sentence of what went wrong, null when they are saved.
Future<String?> useTheirsInCustomer(
  BuildContext context,
  WidgetRef ref, {
  required String workspaceId,
  required BillingParty customer,
  required List<DetailDifference> taken,
}) async {
  final l10n = context.l10n;
  final outcome = await ref
      .read(billingCustomerCommandProvider)
      .save(workspaceId, customer, customerWithTheirs(customer, taken), capacity: customer.capacity);
  if (context.mounted) ref.invalidate(billingCustomersProvider(workspaceId));
  return billingCustomerProblemText(l10n, outcome);
}

/// The notice for the customer [subjectId] of a document; nothing for anybody else, and nothing while a read it needs has
/// not answered: what cannot be read must not hold an invoice back.
class LinkedDetailsWaiting extends ConsumerWidget {
  const LinkedDetailsWaiting({super.key, required this.workspaceId, required this.subjectId, required this.onTaken});

  final String workspaceId;
  final String subjectId;

  /// Called after the details were saved: the document is checked again.
  final VoidCallback onTaken;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // while the app is being filmed the customers are invented ones
    if (ref.watch(recordingPrivacyProvider)) return const SizedBox.shrink();
    final customer = ref
        .watch(billingCustomersProvider(workspaceId))
        .settled
        ?.where((c) => c.subjectId == subjectId)
        .firstOrNull;
    // the links are asked for only where the name stands alone
    if (customer == null || !_nameOnly(customer.draft)) return const SizedBox.shrink();
    final link = ref
        .watch(billingPartyLinksProvider(workspaceId))
        .settled
        ?.where((l) => l.subjectId == subjectId && l.state == BillingPartyLinkState.confirmed)
        .firstOrNull;
    if (link == null) return const SizedBox.shrink();
    final card = ref.watch(businessCardProvider(link.id)).settled;
    if (card == null || !movesAddress(differencesOf(customerDetails(customer), card))) return const SizedBox.shrink();
    final mayChange = ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageBillingCustomers);
    return Padding(
      key: const ValueKey('linked-details-waiting'),
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InlineBanner(
            icon: Icons.location_off_outlined,
            severity: InlineBannerSeverity.info,
            text: context.l10n.linkedDetailsWaiting(customer.displayName),
          ),
          const FormGap.small(),
          LinkedBusinessDetails(
            linkId: link.id,
            mine: customerDetails(customer),
            region: customer.draft.subdivision,
            onUse: mayChange ? (taken) => _take(context, ref, customer, taken) : null,
          ),
        ],
      ),
    );
  }

  /// Takes [taken] over and tells the document.
  Future<String?> _take(BuildContext context, WidgetRef ref, BillingParty customer, List<DetailDifference> taken) async {
    final problem = await useTheirsInCustomer(context, ref, workspaceId: workspaceId, customer: customer, taken: taken);
    if (problem == null) onTaken();
    return problem;
  }

  /// Whether the record says who the customer is and not where.
  static bool _nameOnly(BillingPartyDraft d) => [d.street, d.postalCode, d.city].every((v) => v.trim().isEmpty);
}
