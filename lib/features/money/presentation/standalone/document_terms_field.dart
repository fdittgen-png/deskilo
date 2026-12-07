// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4712 -- the payment terms a quote or a standalone invoice names: the customer's own (none named), or one of the business's
// active payment-term profiles, with one line of what the chosen one says. The composer shows it only while the business keeps
// profiles and has one; the issued invoice freezes what is named here.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../domain/payment_term_profile.dart';
import '../../providers/payment_term_profile_providers.dart';
import '../payment_term_profile_names.dart';

/// The active profiles a document may name, none while the business keeps no profiles.
List<PaymentTermProfile> documentTermsOffer(WidgetRef ref, String workspaceId) {
  if (!ref.watch(paymentTermProfilesOnProvider)) {
    return const <PaymentTermProfile>[];
  }
  final all = ref.watch(paymentTermProfilesProvider(workspaceId)).value;
  // empty-ok: not read yet, nothing to offer
  return all == null ? const [] : activePaymentTermProfiles(all);
}

class DocumentTermsField extends StatelessWidget {
  const DocumentTermsField({
    super.key,
    required this.offer,
    required this.profileId,
    required this.locked,
    required this.onChanged,
  });

  /// The profiles to choose from ([documentTermsOffer]).
  final List<PaymentTermProfile> offer;

  /// The profile the document names; null: the customer's.
  final String? profileId;
  final bool locked;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final chosen = offer.where((p) => p.id == profileId).firstOrNull;
    return AppDropdownField<String?>(
      key: const ValueKey('document-terms-choice'),
      label: l.documentTermsLabel,
      value: chosen?.id,
      helper: chosen == null
          ? l.documentTermsCustomerHelp
          : paymentTermProfileSummary(l, appFormatOf(context), chosen),
      items: [
        (null, l.documentTermsCustomer),
        for (final p in offer) (p.id, paymentTermProfileName(l, p)),
      ],
      onChanged: locked ? null : onChanged,
    );
  }
}
