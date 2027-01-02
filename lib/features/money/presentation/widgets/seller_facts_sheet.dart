// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The short sheet "What your invoices must state": it asks the facts of the business a refused document named, saves
// them with everything else the legal identity holds unchanged, and leaves the person in the document they came from.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceQueries, TaxReferenceSet;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/seller_address.dart' show StoredSeller;
import '../../domain/seller_facts.dart';
import '../../providers/money_providers.dart';
import '../invoice_actions.dart' show sellerKindHere, watchWorkspaceTaxReference, workspaceTaxReference;
import '../screens/money_view_data.dart';
import 'legal_identity_sections.dart';
import 'usual_vat_rates.dart';
import 'vat_answer_fields.dart';

/// Opens the sheet over the [missing] facts of [seller], the business as stored; true when they were saved. Without a
/// seller (no workspace is loaded) there is nothing to ask.
Future<bool> showSellerFactsSheet(BuildContext context, StoredSeller? seller, List<String> missing) async {
  if (seller == null) return false;
  final l10n = context.l10n;
  final form = _SellerFactsForm(seller, missing);
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.sellerFactsTitle,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('seller-facts-save'),
      onDispose: form.dispose,
      validate: () => form.problems(ref, l10n),
      onSubmit: () => form.save(ref),
      builder: (context, refresh) => [_SellerFactsFields(form: form, onAnswer: refresh)],
    ),
  );
}

/// What the sheet holds: the seller as stored, the facts it was opened for and what the person typed.
class _SellerFactsForm {
  _SellerFactsForm(this.seller, this.missing);

  final StoredSeller seller;
  final List<String> missing;

  late final FormControllers fields = FormControllers({
    SellerFactField.street.name: seller.street,
    SellerFactField.postalCode.name: seller.postalCode,
    SellerFactField.city.name: seller.city,
    SellerFactField.legalId.name: seller.legalId,
    SellerFactField.vatId.name: seller.vatId,
  });

  /// The answer about VAT chosen in the sheet; null until there is one.
  late VatRegime? answer = sellerAnswerToStartWith(_held(numberWithoutVat: false));

  /// The flat-rate regime chosen in the sheet; the stored one until then.
  late String flatRate = InvoiceLegal.fromJson(seller.invoiceLegal).flatRateRegime;

  /// Frees the fields; called once, when the sheet goes away.
  void dispose() => fields.dispose();

  /// The controller of [field].
  TextEditingController of(SellerFactField field) => fields[field.name];

  /// What the business has stored; [numberWithoutVat] is its country's rule.
  SellerFactsHeld _held({required bool numberWithoutVat}) => (
    regime: vatRegimeFromWire(seller.vatRegime),
    answered: seller.regimeAnswered,
    vatId: seller.vatId,
    legalId: seller.legalId,
    numberWithoutVat: numberWithoutVat,
  );

  /// The facts asked under the answer chosen now, by the country's rules in [reference].
  SellerFactsAsked asked(TaxReferenceSet? reference) => sellerFactsAsked(
    missing,
    held: _held(numberWithoutVat: reference?.gateOf(seller.country)?.requiresTaxNumber ?? false),
    answer: answer,
  );

  /// What the fields say, trimmed.
  SellerFactsDraft get _draft => (
    street: fields.text(SellerFactField.street.name),
    postalCode: fields.text(SellerFactField.postalCode.name),
    city: fields.text(SellerFactField.city.name),
    regime: answer,
    legalId: fields.text(SellerFactField.legalId.name),
    vatId: fields.text(SellerFactField.vatId.name),
  );

  /// The sentence under each field that stops the save.
  FieldErrors problems(WidgetRef ref, AppLocalizations l10n) {
    final reference = workspaceTaxReference(ref);
    final found = sellerFactsProblems(_draft, asked: asked(reference), reference: reference);
    return {
      for (final MapEntry(key: field, value: problem) in found.entries)
        field.name: switch (problem) {
          SellerFactProblem.empty => l10n.sellerFactsRequired,
          SellerFactProblem.unanswered => l10n.sellerFactsAnswerRequired,
          SellerFactProblem.vatIdFormat => l10n.sellerFactsVatIdFormat,
        },
    };
  }

  /// Saves the asked facts and writes every other stored one back as it is. Null once kept; a failure is thrown, and
  /// the sheet says so and keeps what was typed.
  Future<String?> save(WidgetRef ref) async {
    final draft = _draft;
    final shown = asked(workspaceTaxReference(ref)).shown;
    final address = shown.contains(SellerFact.address);
    final regime = draft.regime ?? vatRegimeFromWire(seller.vatRegime);
    // Read before it is written over: the save writes the template first when its window changes, and this one's never does.
    final template = await ref.read(invoicePdfTemplateProvider.future);
    await ref.read(legalIdentityProvider).save((
      workspaceId: seller.workspaceId,
      vatRegime: vatRegimeWire(regime),
      vatId: shown.contains(SellerFact.vatNumber) ? draft.vatId : seller.vatId,
      legalId: shown.contains(SellerFact.registration) ? draft.legalId : seller.legalId,
      // A business that charges VAT has no reason not to.
      taxExemptionReason: regime == VatRegime.vatRegistered ? '' : seller.taxExemptionReason,
      street: address ? draft.street : seller.street,
      city: address ? draft.city : seller.city,
      postalCode: address ? draft.postalCode : seller.postalCode,
      vatAccount: seller.vatAccount,
      invoiceLegal: withSellerKind(withFlatRateRegime(seller.invoiceLegal, flatRate), sellerKindHere(ref, watch: false)),
      addressWindow: template.addressWindow,
    ), currentTemplate: template, usualRates: usualVatRatesOf(ref, seller.country));
    MoneyViewData.legalIdentitySaved(ref);
    return null;
  }
}

/// The sheet's fields: only those of the facts asked under the answer chosen now.
class _SellerFactsFields extends ConsumerWidget {
  const _SellerFactsFields({required this.form, required this.onAnswer});

  final _SellerFactsForm form;

  /// Draws the sheet again: another answer asks for another number.
  final VoidCallback onAnswer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final reference = watchWorkspaceTaxReference(ref);
    final asked = form.asked(reference);
    final registration = asked.shown.contains(SellerFact.registration);
    final vatNumber = asked.shown.contains(SellerFact.vatNumber);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.sellerFactsIntro, key: const ValueKey('seller-facts-intro')),
        if (asked.shown.contains(SellerFact.address)) ...[
          const FormGap.large(),
          LegalAddressFields(
            country: form.seller.country,
            street: form.of(SellerFactField.street),
            postalCode: form.of(SellerFactField.postalCode),
            city: form.of(SellerFactField.city),
          ),
        ],
        if (asked.shown.contains(SellerFact.vatAnswer)) ...[
          const FormGap.large(),
          VatAnswerFields(
            key: const ValueKey('seller-facts-answer'),
            keyPrefix: 'seller-facts',
            value: form.answer,
            onChanged: (answer) {
              form.answer = answer;
              onAnswer();
            },
            flatRate: form.flatRate,
            onFlatRate: (chosen) {
              form.flatRate = chosen;
              onAnswer();
            },
            country: form.seller.country,
            reference: reference,
            association: InvoiceLegal.isAssociationKind(sellerKindHere(ref)),
          ),
        ],
        if (registration || vatNumber) ...[
          const FormGap.large(),
          SellerNumberFields(
            keyPrefix: 'seller-facts',
            country: form.seller.country,
            legalId: form.of(SellerFactField.legalId),
            vatId: form.of(SellerFactField.vatId),
            showLegalId: registration,
            showVatId: vatNumber,
            legalIdHelper: asked.required.contains(SellerFact.registration) ? null : l10n.sellerFactsRegistrationIfAny,
          ),
        ],
      ],
    );
  }
}
