// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What works in a country, said in one sentence where the country is chosen (setup's country step, Add house). Choosing
// a country is no error, so the sentence informs; the cells behind it open in place for whoever wants them.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/country_names.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/country_summary.dart';
import 'country_coverage_notice.dart';

/// The sentence of [summary] for the country named [country].
String _summaryText(AppLocalizations l10n, CountrySummary summary, String country) => switch (summary) {
  CountrySummary.ready => l10n.countrySummaryReady(country),
  CountrySummary.ownReturn => l10n.countrySummaryOwnReturn(country),
  CountrySummary.noVatReturn => l10n.countrySummaryNoVatReturn(country),
  CountrySummary.invoicesOnly => l10n.countrySummaryInvoicesOnly(country),
};

/// The one sentence for [country], with a button that opens and closes the details of the three operations a country
/// choice rests on. Draws nothing before the workspace's tax reference is ready, as the details do.
class CountrySummaryNotice extends ConsumerStatefulWidget {
  const CountrySummaryNotice({super.key, required this.country});

  /// The code of the country being chosen.
  final String country;

  @override
  ConsumerState<CountrySummaryNotice> createState() => _CountrySummaryNoticeState();
}

/// Keeps whether the details are open.
class _CountrySummaryNoticeState extends ConsumerState<CountrySummaryNotice> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final coverage = watchCountryCoverage(ref, widget.country);
    if (coverage == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final summary = countrySummaryOf(coverage);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InlineBanner(
          key: ValueKey('country-summary-${summary.name}'),
          icon: Icons.info_outline,
          severity: InlineBannerSeverity.info,
          text: _summaryText(l10n, summary, localizedCountryName(l10n, coverage.country)),
          actionLabel: _open ? l10n.featureLess : l10n.featureMore,
          actionKey: const ValueKey('country-summary-toggle'),
          onAction: () => setState(() => _open = !_open),
        ),
        if (_open) ...[
          const FormGap.small(),
          CountryCoverageNotices(
            country: widget.country,
            operations: setupCoverageOperations,
            beforeTheChoice: true,
          ),
        ],
      ],
    );
  }
}
