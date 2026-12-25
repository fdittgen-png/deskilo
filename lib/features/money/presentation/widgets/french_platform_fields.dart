// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The choice of the French platform on the page of the e-invoicing platform: SUPER PDP with its three steps, its price
// and the way to an account, or another platform of the standard interface.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/links/link_launcher.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/french_platform.dart';

/// The sentence under a field that keeps the access from being saved.
String frenchPlatformProblemText(AppLocalizations l10n, FrenchPlatformProblem problem) => switch (problem) {
  FrenchPlatformProblem.addressMissing => l10n.frenchPlatformAddressMissing,
  FrenchPlatformProblem.secretAgain => l10n.frenchPlatformSecretAgain,
};

/// Asks which French platform the business uses, and for SUPER PDP says how to get an account and what it costs.
class FrenchPlatformChoice extends StatelessWidget {
  const FrenchPlatformChoice({super.key, required this.platform, required this.onChanged});

  final FrenchPlatform platform;
  final ValueChanged<FrenchPlatform> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        AppDropdownField<FrenchPlatform>(
          key: const ValueKey('einvoice-french-platform'),
          value: platform,
          label: l10n.frenchPlatformLabel,
          items: [
            (FrenchPlatform.superPdp, l10n.frenchPlatformSuperPdp),
            (FrenchPlatform.other, l10n.frenchPlatformOther),
          ],
          onChanged: (chosen) {
            if (chosen != null) onChanged(chosen);
          },
        ),
        if (platform == FrenchPlatform.superPdp) const _SuperPdpAccount(),
      ],
    );
  }
}

/// The three steps to an account at SUPER PDP, its price with the day it was read, and then the link.
class _SuperPdpAccount extends ConsumerWidget {
  const _SuperPdpAccount();

  /// Opens SUPER PDP's own site; an app that finds no browser says where to go.
  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final opened = await ref.read(linkLauncherProvider)(superPdpSite);
    if (!opened && context.mounted) AppSnack.error(context, context.l10n.frenchPlatformNotOpened('$superPdpSite'));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    String euros(int cents) => format.money(cents, currency: SuperPdpPrices.currency);
    final steps = [l10n.frenchPlatformStepAccount, l10n.frenchPlatformStepAccess, l10n.frenchPlatformStepSave];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        for (final (index, step) in steps.indexed) ...[
          Text('${index + 1}. $step', key: ValueKey('french-platform-step-${index + 1}')),
          const FormGap.small(),
        ],
        Text(
          l10n.frenchPlatformPrice(
            euros(SuperPdpPrices.perInvoice),
            euros(SuperPdpPrices.perYearAtLeast),
            euros(SuperPdpPrices.identityCheck),
            format.dates(DateShape.longDate).format(SuperPdpPrices.readOn),
          ),
          key: const ValueKey('french-platform-price'),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const ValueKey('french-platform-open'),
            onPressed: () => _open(context, ref),
            icon: const Icon(Icons.open_in_new),
            label: Text(l10n.frenchPlatformOpen),
          ),
        ),
      ],
    );
  }
}
