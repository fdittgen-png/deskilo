// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5116 -- on the VAT returns, what the country's return file is in this build and what to do: the cell of the
// country coverage (`countryCoverage`), never a "supported" badge. A writer tested only here says so; a country with
// no writer, or none of its modules, says where the return goes instead.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../application/jurisdiction/installed_coverage.dart';
import 'country_coverage_notice.dart';

/// The VAT filing cell on the VAT returns screen, over the business's country and the rules of the given day.
class VatFilingCoverageNotice extends StatelessWidget {
  const VatFilingCoverageNotice({super.key, required this.country, required this.reference, required this.day});

  /// The business's country, its tax reference and the day (`YYYY-MM-DD`) whose rules apply.
  final String country;
  final TaxReferenceSet reference;
  final String day;

  @override
  Widget build(BuildContext context) {
    final coverage = installedCountryCoverage(country, reference.on(day));
    final status = coverage[CoverageOperation.vatFiling].status;
    final known = coverageSettled(status);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: InlineBanner(
        key: const ValueKey('vat-decl-coverage'),
        icon: known ? Icons.info_outline : Icons.report_outlined,
        severity: known ? InlineBannerSeverity.info : InlineBannerSeverity.error,
        text: vatFilingCoverageText(context.l10n, coverage),
      ),
    );
  }
}
