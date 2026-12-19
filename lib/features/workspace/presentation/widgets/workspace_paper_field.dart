// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3852 — the paper the business's documents are printed on: the country's
// usual one unless another the country allows is chosen. The papers offered
// are the country's row's; when it allows one only, the helper says why.
import 'package:deskilo_document_model/paper.dart';
import 'package:flutter/material.dart';

import '../../../../core/country/country_catalog.dart';
import '../../../../core/i18n/country_names.dart';
import '../../../../core/i18n/country_recovery.dart';
import '../../../../core/jurisdiction/installed_payment_slips.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../l10n/app_localizations.dart';

/// The name of [paper] as the settings show it.
String _paperName(AppLocalizations l10n, Paper paper) => switch (paper) {
  Paper.a4 => l10n.workspacePaperA4,
  Paper.letter => l10n.workspacePaperLetter,
  // #4481 -- a till roll is never a business's paper (Paper.sheets); named by its wire where a stored value says one
  Paper.roll80 || Paper.roll58 => paper.wire,
};

/// Why a business of [country] has no choice of paper, or null when it has.
String? _paperOnlyReason(AppLocalizations l10n, Country country) {
  if (country.papers.length != 1) return null;
  final only = _paperName(l10n, country.papers.single);
  return paymentSlipOf(country.code) != null
      ? l10n.workspacePaperOnlySlip(only)
      : l10n.workspacePaperOnly(only);
}

/// The paper choice of the settings form, held by [paper]: null follows
/// [countryCode].
class WorkspacePaperField extends StatelessWidget {
  const WorkspacePaperField({
    super.key,
    required this.countryCode,
    required this.paper,
    required this.enabled,
  });

  final String countryCode;
  final ValueNotifier<Paper?> paper;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final country = CountryCatalog.lookup(countryCode);
    if (country == null) return _unknownCountry(l10n);
    final only = _paperOnlyReason(l10n, country);
    return ValueListenableBuilder<Paper?>(
      valueListenable: paper,
      builder: (context, chosen, _) => AppDropdownField<Paper?>(
        key: const Key('workspaceSettingsPaper'),
        label: l10n.workspacePaperLabel,
        helper: only ?? l10n.workspacePaperHelper,
        value: country.papers.contains(chosen) ? chosen : null,
        items: [
          (
            null,
            l10n.workspacePaperFollows(_paperName(l10n, country.paper), localizedCountryName(l10n, country.code)),
          ),
          if (only == null)
            for (final p in country.papers) (p, _paperName(l10n, p)),
        ],
        onChanged: enabled && only == null ? (p) => paper.value = p : null,
      ),
    );
  }

  /// #5115 -- a country the app does not list allows no paper it could name: the stored choice stays as it is, each
  /// document otherwise keeps its design's paper, and the helper says how to recover.
  Widget _unknownCountry(AppLocalizations l10n) => ValueListenableBuilder<Paper?>(
        valueListenable: paper,
        builder: (context, chosen, _) => AppDropdownField<Paper?>(
          key: const Key('workspaceSettingsPaper'),
          label: l10n.workspacePaperLabel,
          helper: countryRecoveryText(l10n, CountryCatalog.resolve(countryCode)) ?? l10n.workspacePaperHelper,
          value: chosen,
          items: [
            (null, l10n.workspacePaperByDesign),
            if (chosen != null) (chosen, _paperName(l10n, chosen)),
          ],
          onChanged: null,
        ),
      );
}
