// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4712 -- the payment terms a quote or a standalone invoice names: the customer's own (none named), or one of the business's
// active payment-term profiles, with one line of what the chosen one says. Shown only while the business keeps profiles and has
// one; the issued invoice freezes what is named here.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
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

class DocumentTermsField extends ConsumerWidget {
  const DocumentTermsField({
    super.key,
    required this.workspaceId,
    required this.profileId,
    required this.keyPrefix,
    required this.locked,
    required this.onChanged,
  });

  final String workspaceId;

  /// The profile the document names; null: the customer's.
  final String? profileId;

  /// The prefix of the field's key (`<prefix>-terms`).
  final String keyPrefix;
  final bool locked;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offer = documentTermsOffer(ref, workspaceId);
    if (offer.isEmpty) return const SizedBox.shrink();
    final l = context.l10n;
    final chosen = offer.where((p) => p.id == profileId).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String?>(
          key: ValueKey('$keyPrefix-terms'),
          isExpanded: true,
          initialValue: chosen?.id,
          decoration: InputDecoration(
            labelText: l.documentTermsLabel,
            helperText: chosen == null
                ? l.documentTermsCustomerHelp
                : paymentTermProfileSummary(l, appFormatOf(context), chosen),
            helperMaxLines: 2,
          ),
          items: [
            DropdownMenuItem<String?>(
              child: Text(
                l.documentTermsCustomer,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            for (final p in offer)
              DropdownMenuItem<String?>(
                value: p.id,
                child: Text(
                  paymentTermProfileName(l, p),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: locked ? null : onChanged,
        ),
        const FormGap(),
      ],
    );
  }
}
