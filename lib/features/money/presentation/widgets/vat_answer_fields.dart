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
import '../../../../core/time/business_calendar.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/form_choice_controls.dart' show FieldProblem;
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/radio_row.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/seller_identity.dart';

/// How a business stands towards VAT, in the words of the person who answers.
String vatAnswerLabel(AppLocalizations l10n, VatRegime regime) => switch (regime) {
  VatRegime.vatRegistered => l10n.vatAnswerCharges,
  VatRegime.exempt => l10n.vatAnswerSmall,
  VatRegime.notSubject => l10n.vatAnswerOutside,
};

/// The three answers about VAT, and under the chosen one the legal text an invoice without VAT prints.
class VatAnswerFields extends ConsumerStatefulWidget {
  const VatAnswerFields({
    super.key,
    required this.keyPrefix,
    required this.value,
    required this.onChanged,
    required this.country,
    required this.reference,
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

  /// The text the law gives this answer in the business's country on the business's day, as an invoice of today prints it;
  /// empty while the rows are read.
  String get _legalText => switch ((widget.reference, widget.value)) {
    (final reference?, final value?) => defaultExemptionMention(
      widget.country,
      value,
      asOf: isoDay(businessDayOf(ref.read(businessCalendarProvider), ref.read(clockProvider).now())),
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
          const FormGap.small(),
          if (!own && _legalText.isNotEmpty)
            Text(l10n.vatAnswerPrints(_legalText), key: ValueKey('${widget.keyPrefix}-legal-text')),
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
          AppTextField(
            key: ValueKey('$keyPrefix-legal-id'),
            controller: legalId,
            fieldKey: 'legalId',
            helper: legalIdHelper,
            label: name.isEmpty ? l10n.legalIdentityLegalId : l10n.legalIdentityLegalIdNamed(name),
            help: HelpDot(l10n.helpTopicLegalIdentity, anchor: HelpAnchor.legalLegalId),
          ),
          if (showVatId) const FormGap(),
        ],
        if (showVatId)
          AppTextField(
            key: ValueKey('$keyPrefix-vat-id'),
            controller: vatId,
            fieldKey: 'vatId',
            textCapitalization: TextCapitalization.characters,
            label: l10n.legalIdentityVatId,
            help: HelpDot(l10n.helpTopicVat, anchor: MoneyHelpAnchor.moneyVatNumber),
          ),
      ],
    );
  }
}
