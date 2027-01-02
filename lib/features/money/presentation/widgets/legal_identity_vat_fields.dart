// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4662 -- the VAT section of the legal identity page, for a business registered for VAT: the customer's tax across
// the border (#895), when the tax falls due (#896/#2355) and how often the return is filed (#2357), the VAT account,
// and the rates in force (#4658). The page keeps the values; this section shows them and says what changed.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart'
    show VatDeclarationPeriod, VatTaxPointOption;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/help_row.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/field_pair.dart';
import '../../domain/vat_rates_in_force.dart';
import '../../providers/money_providers.dart';
import 'legal_identity_hints.dart';
import 'vat_declaration_period_field.dart';
import 'vat_tax_point_field.dart';

/// The VAT fields of a business registered for VAT.
class LegalIdentityVatFields extends ConsumerWidget {
  const LegalIdentityVatFields({
    super.key,
    required this.reverseCharge,
    required this.onReverseCharge,
    required this.taxPoint,
    required this.onTaxPoint,
    required this.declarationPeriod,
    required this.onDeclarationPeriod,
    required this.vatAccount,
    required this.country,
    required this.declarations,
    required this.rates,
  });

  /// The business's country: when its tax may fall due.
  final String country;

  /// Whether the business files VAT returns here (vatDeclarations): how often is asked beside when.
  final bool declarations;

  /// Whether the business keeps its own VAT rates (vatManagement): the rates in force, opened from here.
  final bool rates;

  final bool reverseCharge;
  final ValueChanged<bool> onReverseCharge;
  final VatTaxPointOption taxPoint;
  final ValueChanged<VatTaxPointOption> onTaxPoint;

  /// Null until the owner chooses: the fallback is shown.
  final VatDeclarationPeriod? declarationPeriod;
  final ValueChanged<VatDeclarationPeriod> onDeclarationPeriod;
  final TextEditingController vatAccount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (readsStandIn(ref, [vatRatesProvider]) case final s?) return s;
    final l10n = context.l10n;
    final inForce = ref
        .watch(vatRatesProvider)
        .requireValue
        .inForce; // #4658 only a rate in force is a rate
    // #896/#2355 -- when the tax falls due, as the country allows.
    final taxPointField = VatTaxPointField(
      key: const ValueKey('legal-identity-tax-point'),
      country: country,
      value: taxPoint,
      onChanged: onTaxPoint,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // #895 -- the customer's tax, across the border.
        SwitchListTile(
          key: const ValueKey('legal-identity-reverse-charge'),
          contentPadding: EdgeInsets.zero,
          value: reverseCharge,
          title: Text(l10n.reverseChargeTitle),
          subtitle: Text(l10n.reverseChargeSubtitle),
          onChanged: onReverseCharge,
        ),
        const FormGap.small(),
        // #2357 -- how often the return is filed, beside when the tax falls due (#4644).
        if (declarations)
          FieldPair(
            values: (
              vatTaxPointChosen(context, ref, country: country, value: taxPoint),
              vatDeclarationPeriodName(l10n, declarationPeriod ?? VatDeclarationPeriod.fallback),
            ),
            first: taxPointField,
            second: VatDeclarationPeriodField(
              key: const ValueKey('legal-identity-period-field'),
              value: declarationPeriod ?? VatDeclarationPeriod.fallback,
              onChanged: onDeclarationPeriod,
            ),
          )
        else
          taxPointField,
        if (inForce.isEmpty)
          InlineBanner(
            key: const ValueKey('legal-identity-vat-warning'),
            icon: Icons.warning_amber_outlined,
            text: l10n.legalIdentityVatWarning,
          ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('legal-identity-vat-account'),
          controller: vatAccount,
          label: l10n.vatAccountField,
          helper: vatAccountHintOf(l10n, country),
          help: HelpDot(l10n.helpTopicVat, anchor: MoneyHelpAnchor.moneyVatAccount),
        ),
        if (rates)
          HelpRow(
            key: const ValueKey('legal-identity-vat-rates'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.percent),
            title: l10n.vatRatesTile,
            topic: l10n.helpTopicVat,
            anchor: MoneyHelpAnchor.moneyVatRates,
            subtitle: inForce.isEmpty
                ? Text(l10n.vatEmpty)
                : Text(
                    inForce
                        .map(
                          (rate) =>
                              '${rate.label} (${appFormatOf(context).ratePercent(rate.percent)})',
                        )
                        .join(' · '),
                  ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.vat),
          ),
      ],
    );
  }
}
