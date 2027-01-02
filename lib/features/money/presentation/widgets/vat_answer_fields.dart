// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one question about VAT and the two numbers of a business. The legal identity page and the setup guide ask them
// with the same widgets, so an answer means the same on both.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/parties/party_number_doubts.dart';
import '../../../../core/time/business_calendar.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/form_choice_controls.dart' show FieldProblem;
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/radio_row.dart';
import '../../../../core/ui/party_number_check.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/seller_identity.dart';
import '../invoice_actions.dart' show storedAsAssociation;

/// How a business stands towards VAT, in the words of the person who answers.
String vatAnswerLabel(AppLocalizations l10n, VatRegime regime) => switch (regime) {
  VatRegime.vatRegistered => l10n.vatAnswerCharges,
  VatRegime.exempt => l10n.vatAnswerSmall,
  VatRegime.notSubject => l10n.vatAnswerOutside,
};

/// The three answers about VAT, under an answer without VAT the flat-rate regime where the country has more than one, and
/// the legal text an invoice without VAT prints.
class VatAnswerFields extends ConsumerStatefulWidget {
  const VatAnswerFields({
    super.key,
    required this.keyPrefix,
    required this.value,
    required this.onChanged,
    required this.country,
    required this.reference,
    required this.flatRate,
    required this.onFlatRate,
    this.association,
    this.reason,
    this.reasonHelper,
  });

  /// Tells the page's controls apart from the guide's, for the recorder and the tests.
  final String keyPrefix;

  /// The answer given; null while nobody chose one.
  final VatRegime? value;
  final ValueChanged<VatRegime> onChanged;
  final String country;

  /// The tax rows that hold the legal texts; null while they are read.
  final TaxReferenceSet? reference;

  /// The flat-rate regime the business says it is under; empty for the ordinary one. Asked only where its country has another.
  final String flatRate;
  final ValueChanged<String> onFlatRate;

  /// Whether the business is an association, as the page says it; null where the page does not say, and what is stored decides, as it does for
  /// an invoice.
  final bool? association;

  /// The person's own text instead of the legal one; null where it cannot be changed.
  final TextEditingController? reason;
  final String? reasonHelper;

  @override
  ConsumerState<VatAnswerFields> createState() => _VatAnswerFieldsState();
}

class _VatAnswerFieldsState extends ConsumerState<VatAnswerFields> {
  /// The name a form gives the question when no answer is chosen.
  static const _fieldKey = 'vatRegime';

  /// Whether the person asked for a text of their own.
  bool _ownText = false;

  /// Takes the answer over. A business that charges VAT has no reason not to, so its stored one goes.
  void _pick(VatRegime? picked) {
    if (picked == null) return;
    if (picked == VatRegime.vatRegistered) {
      widget.reason?.clear();
      _ownText = false;
    }
    FormErrorsScope.maybeOf(context)?.onEdit(_fieldKey);
    widget.onChanged(picked);
  }

  /// Today in the time zone of the business: the day whose law the form speaks of.
  String get _today => isoDay(businessDayOf(ref.read(businessCalendarProvider), ref.read(clockProvider).now()));

  /// Whether the flat-rate regime is asked under the answer given.
  bool get _asksFlatRate => switch (widget.reference) {
    final reference? => offersAssociationsFlatRate(widget.country, widget.value, asOf: _today, reference: reference),
    null => false,
  };

  /// The sentence the country has for an association under the answer given; null for any other business and where the
  /// country has none.
  String? get _associationText => switch ((widget.reference, widget.value)) {
    (final reference?, final value?) => associationMention(
      widget.country,
      value,
      association: widget.association ?? storedAsAssociation(ref),
      flatRate: widget.flatRate,
      asOf: _today,
      reference: reference,
    ),
    _ => null,
  };

  /// The text the law gives this answer in the business's country on the business's day, as an invoice of today prints it;
  /// empty while the rows are read.
  String get _legalText => switch ((widget.reference, widget.value)) {
    (final reference?, final value?) =>
      _associationText ??
          defaultExemptionMention(
            widget.country,
            value,
            flatRate: widget.flatRate,
            asOf: _today,
            reference: reference,
          ),
    _ => '',
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final reason = widget.reason;
    final own = reason != null && (_ownText || reason.text.isNotEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(l10n.vatAnswerQuestion, style: Theme.of(context).textTheme.titleSmall)),
            HelpDot(l10n.helpTopicVat, anchor: MoneyHelpAnchor.moneyVatRegime),
          ],
        ),
        RadioGroup<VatRegime>(
          key: ValueKey('${widget.keyPrefix}-regime'),
          groupValue: widget.value,
          onChanged: _pick,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final regime in const [VatRegime.vatRegistered, VatRegime.exempt, VatRegime.notSubject])
                RadioRow<VatRegime>(
                  key: ValueKey('${widget.keyPrefix}-regime-${vatRegimeWire(regime)}'),
                  value: regime,
                  title: Text(vatAnswerLabel(l10n, regime)),
                ),
            ],
          ),
        ),
        const FieldProblem(fieldKey: _fieldKey),
        if (widget.value case final value? when value != VatRegime.vatRegistered) ...[
          if (_asksFlatRate) ...[
            const FormGap(),
            _FlatRateChoice(
              key: ValueKey('${widget.keyPrefix}-flat-rate-choice'),
              keyPrefix: widget.keyPrefix,
              value: widget.flatRate,
              onChanged: widget.onFlatRate,
            ),
          ],
          const FormGap.small(),
          if (!own && _legalText.isNotEmpty)
            Text(l10n.vatAnswerPrints(_legalText), key: ValueKey('${widget.keyPrefix}-legal-text')),
          // the sentence names a provision with conditions, so the form says whom it holds for and what the others choose
          if (!own && _associationText != null)
            Text(
              l10n.vatAnswerAssociationHolds(vatAnswerLabel(l10n, VatRegime.exempt)),
              key: ValueKey('${widget.keyPrefix}-association-holds'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (own)
            AppTextField(
              key: ValueKey('${widget.keyPrefix}-reason'),
              controller: reason,
              maxLines: 2,
              label: l10n.legalIdentityExemptionReason,
              helper: widget.reasonHelper,
              help: HelpDot(l10n.helpTopicVat, anchor: MoneyHelpAnchor.moneyVatExemptionReason),
            )
          else if (reason != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                key: ValueKey('${widget.keyPrefix}-other-text'),
                onPressed: () => setState(() => _ownText = true),
                child: Text(l10n.vatAnswerOtherText),
              ),
            ),
        ],
      ],
    );
  }
}

/// Which flat-rate regime a business without VAT is under. Nothing is guessed from what the business is: the sentence below
/// says whom the second answer is for, and the ordinary one stands until a person chooses.
class _FlatRateChoice extends StatelessWidget {
  const _FlatRateChoice({super.key, required this.keyPrefix, required this.value, required this.onChanged});

  final String keyPrefix;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(l10n.flatRateQuestion, style: Theme.of(context).textTheme.titleSmall)),
            HelpDot(l10n.helpTopicVat, anchor: MoneyHelpAnchor.moneyVatFlatRate),
          ],
        ),
        RadioGroup<String>(
          key: ValueKey('$keyPrefix-flat-rate'),
          groupValue: value,
          onChanged: (picked) => onChanged(picked ?? value),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RadioRow<String>(
                key: ValueKey('$keyPrefix-flat-rate-ordinary'),
                value: '',
                title: Text(l10n.flatRateOrdinary),
              ),
              RadioRow<String>(
                key: ValueKey('$keyPrefix-flat-rate-associations'),
                value: associationsFlatRate,
                title: Text(l10n.flatRateAssociations),
              ),
            ],
          ),
        ),
        Text(l10n.flatRateAssociationsHint, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

/// The registration number and the VAT number of a business. A page that keeps both shows both: a change of the answer
/// about VAT must not lose a number. The short sheet shows the one that is missing.
class SellerNumberFields extends StatelessWidget {
  const SellerNumberFields({
    super.key,
    required this.keyPrefix,
    required this.country,
    required this.legalId,
    required this.vatId,
    this.showLegalId = true,
    this.showVatId = true,
    this.legalIdHelper,
  });

  final String keyPrefix;
  final String country;
  final TextEditingController legalId;
  final TextEditingController vatId;

  /// False where the country's own fields already ask for this number under another name.
  final bool showLegalId;

  /// False where only the registration number is asked.
  final bool showVatId;

  /// What the registration number's field says when it may stay empty.
  final String? legalIdHelper;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final name = sellerRegistrationNameOf(country);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showLegalId) ...[
          PartyNumberCheck(
            number: legalId,
            doubtOf: (number, _) => registrationDoubt(number, country: country),
            child: AppTextField(
              key: ValueKey('$keyPrefix-legal-id'),
              controller: legalId,
              fieldKey: 'legalId',
              helper: legalIdHelper,
              label: name.isEmpty ? l10n.legalIdentityLegalId : l10n.legalIdentityLegalIdNamed(name),
              help: HelpDot(l10n.helpTopicLegalIdentity, anchor: HelpAnchor.legalLegalId),
            ),
          ),
          if (showVatId) const FormGap(),
        ],
        if (showVatId)
          PartyNumberCheck(
            number: vatId,
            besides: [legalId],
            doubtOf: (number, forms) => vatNumberDoubt(number, reference: forms, registration: legalId.text, country: country),
            child: AppTextField(
              key: ValueKey('$keyPrefix-vat-id'),
              controller: vatId,
              fieldKey: 'vatId',
              textCapitalization: TextCapitalization.characters,
              label: l10n.legalIdentityVatId,
              help: HelpDot(l10n.helpTopicVat, anchor: MoneyHelpAnchor.moneyVatNumber),
            ),
          ),
      ],
    );
  }
}
