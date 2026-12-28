// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The address block of the identity form, as the envelope window and the invoice will print it.
import 'package:flutter/material.dart';

import '../../../../core/i18n/country_names.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/personal_info.dart';
import '../courtesy_words.dart';

/// Shows [value] exactly as documents print it, so what the person sees while typing is what gets posted.
class PersonalInfoPreview extends StatelessWidget {
  const PersonalInfoPreview({required this.value, required this.workspaceCountry, super.key});

  /// What the form holds now.
  final PersonalInfo value;

  /// The country of the business: the block names a country only abroad.
  final String workspaceCountry;

  /// The block under the name; a word when nothing is filled in yet.
  String _lines(AppLocalizations l10n) {
    final lines = [
      value.fullName,
      value.postalBlock(
        workspaceCountry: workspaceCountry,
        courtesyWord: courtesyWord(l10n, value.courtesy),
        countryName: (code) => localizedCountryName(l10n, code),
      ),
    ].where((l) => l.isNotEmpty).join('\n');
    return lines.isEmpty ? l10n.personalInfoNone : lines;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(l10n.personalInfoPreview, style: theme.textTheme.labelLarge),
        const SizedBox(height: AppSpacing.xs),
        Container(
          key: const ValueKey('personal-info-preview'),
          width: double.infinity,
          padding: AppSpacing.mdAll,
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: AppRadius.mdAll,
          ),
          child: Text(_lines(l10n), style: theme.textTheme.bodyMedium),
        ),
      ],
    );
  }
}
