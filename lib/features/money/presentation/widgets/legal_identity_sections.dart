// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../providers/credit_providers.dart' show invoicingBusinessProvider;
import 'legal_form_field.dart';

/// #480 -- the statutory mention lines the documents print, one controller
/// per line.
class LegalMentionControllers {
  final form = LegalFormState();
  final registration = TextEditingController();
  final paymentTerms = TextEditingController();
  final latePenalty = TextEditingController();
  final recovery = TextEditingController();
  final escompte = TextEditingController();
  final insurance = TextEditingController();
  final special = TextEditingController();

  void load(InvoiceLegal legal) {
    form.load(legal);
    registration.text = legal.registration;
    paymentTerms.text = legal.paymentTerms;
    latePenalty.text = legal.latePenalty;
    recovery.text = legal.recoveryIndemnity;
    escompte.text = legal.escompte;
    insurance.text = legal.insurance;
    special.text = legal.specialMentions;
  }

  /// #4646 -- fires on every keystroke in a mention or the legal form.
  Listenable get changes =>
      Listenable.merge([form.changes, registration, paymentTerms, latePenalty, recovery, escompte, insurance, special]);

  void dispose() {
    form.dispose();
    for (final c in [
      registration,
      paymentTerms,
      latePenalty,
      recovery,
      escompte,
      insurance,
      special,
    ]) {
      c.dispose();
    }
  }
}

/// The street, postal code and city of the seller.
class LegalAddressFields extends StatelessWidget {
  const LegalAddressFields({
    super.key,
    required this.street,
    required this.postalCode,
    required this.city,
  });

  final TextEditingController street;
  final TextEditingController postalCode;
  final TextEditingController city;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget help() =>
        HelpDot(l10n.helpTopicLegalIdentity, anchor: HelpAnchor.legalAddress);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('legal-identity-street'),
          controller: street,
          decoration: InputDecoration(
            labelText: l10n.siteStreet,
            suffixIcon: help(),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            SizedBox(
              width: 120,
              child: TextField(
                key: const ValueKey('legal-identity-postal-code'),
                controller: postalCode,
                decoration: InputDecoration(
                  labelText: l10n.legalIdentityPostalCode,
                  suffixIcon: help(),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: TextField(
                key: const ValueKey('legal-identity-city'),
                controller: city,
                decoration: InputDecoration(
                  labelText: l10n.legalIdentityCity,
                  suffixIcon: help(),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The mention lines (#480), with the statutory default (or an example) as
/// the helper so the owner sees what an empty field prints; an association
/// (#484) gets its own hints.
class LegalMentionFields extends ConsumerWidget {
  const LegalMentionFields({
    super.key,
    required this.controllers,
    required this.sellerKind,
  });

  final LegalMentionControllers controllers;
  final String sellerKind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final business = ref.watch(invoicingBusinessProvider);
    final association = InvoiceLegal.isAssociationKind(sellerKind);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LegalFormField(
          state: controllers.form,
          country: business.country,
          currency: business.currency,
          association: association,
          textField: _mentionField(
            context,
            'legal-identity-legal-form-own',
            controllers.form.text,
            l10n.invoiceLegalFormField,
            hint: association
                ? (l10n.invoiceLegalFormHintAssociation)
                : l10n.invoiceLegalFormHint,
            anchor: HelpAnchor.legalForm,
          ),
        ),
        _mentionField(
          context,
          'legal-identity-registration',
          controllers.registration,
          l10n.invoiceLegalRegistrationField,
          hint: association
              ? (l10n.invoiceLegalRegistrationHintAssociation)
              : l10n.invoiceLegalRegistrationHint,
          anchor: HelpAnchor.legalRegistration,
        ),
        _mentionField(
          context,
          'legal-identity-payment-terms',
          controllers.paymentTerms,
          l10n.invoiceLegalPaymentTermsField,
          hint: l10n.invoiceLegalPaymentTermsDefault,
          anchor: HelpAnchor.legalPaymentTerms,
        ),
        _mentionField(
          context,
          'legal-identity-late-penalty',
          controllers.latePenalty,
          l10n.invoiceLegalLatePenaltyField,
          hint: l10n.invoiceLegalLatePenaltyDefault,
          anchor: HelpAnchor.legalLatePenalty,
        ),
        _mentionField(
          context,
          'legal-identity-recovery',
          controllers.recovery,
          l10n.invoiceLegalRecoveryField,
          hint: l10n.invoiceLegalRecoveryDefault,
          anchor: HelpAnchor.legalRecovery,
        ),
        _mentionField(
          context,
          'legal-identity-escompte',
          controllers.escompte,
          l10n.invoiceLegalEscompteField,
          hint: l10n.invoiceLegalEscompteDefault,
          anchor: HelpAnchor.legalEscompte,
        ),
        _mentionField(
          context,
          'legal-identity-insurance',
          controllers.insurance,
          l10n.invoiceLegalInsuranceField,
          anchor: HelpAnchor.legalInsurance,
        ),
        _mentionField(
          context,
          'legal-identity-special',
          controllers.special,
          l10n.invoiceLegalSpecialField,
          anchor: HelpAnchor.legalSpecialMentions,
        ),
      ],
    );
  }
}

/// One mention line: capped, with the statutory default (or an
/// example) as the helper so the owner sees what an empty field
/// prints.
Widget _mentionField(
  BuildContext context,
  String key,
  TextEditingController controller,
  String label, {
  required String anchor,
  String? hint,
}) {
  final l10n = context.l10n;
  return Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: TextField(
      key: ValueKey(key),
      controller: controller,
      maxLength: InvoiceLegal.maxFieldLength,
      maxLines: 2,
      minLines: 1,
      decoration: InputDecoration(
        labelText: label,
        helperText: hint,
        helperMaxLines: 3,
        counterText: '',
        suffixIcon: HelpDot(l10n.helpTopicLegalIdentity, anchor: anchor),
      ),
    ),
  );
}

/// The statutory-mentions heading, who sells (a company or an
/// association) and who buys (#484, #1916): the two choices that decide
/// which clauses the documents print.
class LegalPartyFields extends StatelessWidget {
  const LegalPartyFields({
    super.key,
    required this.sellerKind,
    required this.customerCapacity,
    required this.capacityName,
    required this.onSellerKind,
    required this.onCustomerCapacity,
  });

  /// '' = company/business, 'association' = non-profit.
  final String sellerKind;
  final String customerCapacity;
  final String Function(String wire) capacityName;
  final ValueChanged<String> onSellerKind;
  final ValueChanged<String> onCustomerCapacity;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // #480 — the statutory mention lines the documents print.
        Text(
          l10n.invoiceLegalSection,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          l10n.invoiceLegalIntro,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: AppSpacing.md),
        // #484 — associations invoice differently: no B2B clause
        // defaults, RNA instead of a trade register, an exemption
        // mention instead of VAT.
        Row(children: [
          Expanded(
            child: SegmentedButton<String>(
              key: const ValueKey('legal-identity-kind'),
              segments: [
                ButtonSegment(
                  value: '',
                  label: Text(
                      l10n.invoiceLegalKindCompany),
                ),
                ButtonSegment(
                  value: 'association',
                  label: Text(l10n.invoiceLegalKindAssociation),
                ),
              ],
              selected: {sellerKind},
              onSelectionChanged: (selection) =>
                  onSellerKind(selection.first),
            ),
          ),
          HelpDot(
            l10n.helpTopicLegalIdentity,
            anchor: HelpAnchor.legalSellerKind,
          ),
        ]),
        const SizedBox(height: AppSpacing.md),
        // #1916 — the customers' capacity decides the clauses, not the
        // seller's legal form; a member's own capacity wins.
        Text(l10n.invoiceLegalCustomerCapacityField),
        const SizedBox(height: AppSpacing.xs),
        SegmentedButton<String>(
          key: const ValueKey('legal-identity-capacity'),
          segments: [
            for (final wire in const ['', 'business', 'consumer'])
              ButtonSegment(
                value: wire,
                label: Text(capacityName(wire)),
              ),
          ],
          selected: {customerCapacity},
          onSelectionChanged: (selection) =>
              onCustomerCapacity(selection.first),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          l10n.invoiceLegalCustomerCapacityHint,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }
}

/// The VAT regime the business declares, with its help (#4644: a widget of its own, the first field of the legal
/// identity page's VAT status).
class LegalRegimeField extends StatelessWidget {
  const LegalRegimeField({super.key, required this.value, required this.onChanged});

  final VatRegime value;
  final ValueChanged<VatRegime> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(
          child: DropdownButtonFormField<VatRegime>(
            key: const ValueKey('legal-identity-regime'),
            isExpanded: true, // #1869 C: overflowed a phone
            initialValue: value,
            items: [
              DropdownMenuItem(value: VatRegime.notSubject, child: Text(l10n.legalIdentityRegimeNotSubject)),
              DropdownMenuItem(value: VatRegime.exempt, child: Text(l10n.legalIdentityRegimeExempt)),
              DropdownMenuItem(value: VatRegime.vatRegistered, child: Text(l10n.legalIdentityRegimeVatRegistered)),
            ],
            onChanged: (picked) => onChanged(picked ?? value),
            decoration: InputDecoration(
              labelText: l10n.legalIdentityRegime,
              helperMaxLines: 3,
              helperText: l10n.legalIdentityRegimeHint,
            ),
          ),
        ),
        HelpDot(l10n.helpTopicVat, anchor: HelpAnchor.moneyVatRegime),
      ],
    );
  }
}
