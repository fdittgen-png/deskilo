// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/links/link_launcher.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_snack.dart';
import '../../domain/french_platform.dart';
import '../../providers/money_providers.dart';

/// Says that a rejection here does not reach the supplier of an invoice the platform handed over, with the way to the
/// platform where the app knows its site.
class RejectOnPlatformNote extends ConsumerWidget {
  const RejectOnPlatformNote({super.key});

  /// Opens SUPER PDP's own site; an app that finds no browser says where to go.
  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final opened = await ref.read(linkLauncherProvider)(superPdpSite);
    if (!opened && context.mounted) AppSnack.error(context, context.l10n.frenchPlatformNotOpened('$superPdpSite'));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final siteKnown = switch (ref.watch(eInvoiceStatusProvider)) {
      AsyncData(:final value) => FrenchPlatform.of(value.fields) == FrenchPlatform.superPdp,
      _ => false,
    };
    return Column(
      key: const ValueKey('reject-on-platform'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.sm),
        Text(l10n.eInvoiceArrivedRejectThere),
        if (siteKnown)
          TextButton(
            key: const ValueKey('reject-on-platform-open'),
            onPressed: () => _open(context, ref),
            child: Text(l10n.eInvoiceArrivedPlatformSite(superPdpName)),
          ),
      ],
    );
  }
}
