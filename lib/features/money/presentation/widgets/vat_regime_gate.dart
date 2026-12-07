// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4695 -- the VAT declarations of a business that charges no VAT: a note, with the way to the setting for the one who
// sets it (the owner's legal identity).
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/inline_banner.dart';

class VatRegimeGate extends StatelessWidget {
  const VatRegimeGate({super.key, required this.setsRegime});

  /// The reader sets the VAT regime (acts as the owner): the note leads them there.
  final bool setsRegime;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: AppSpacing.lgAll,
      child: InlineBanner(
        key: const ValueKey('vat-decl-regime-gate'),
        icon: Icons.gavel_outlined,
        severity: InlineBannerSeverity.info,
        text: l10n.vatDeclRegimeGate,
        actionLabel: setsRegime ? l10n.vatDeclOpenVatSettings : null,
        actionKey: const ValueKey('vat-decl-open-vat-settings'),
        onAction: setsRegime ? () => context.push(Routes.legalIdentity) : null,
      ),
    );
  }
}
