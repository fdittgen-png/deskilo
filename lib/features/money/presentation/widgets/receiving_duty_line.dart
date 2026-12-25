// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../domain/french_platform.dart';
import '../../providers/money_providers.dart';

/// The one line a French business without a platform reads: it must be able to receive electronic invoices. With a
/// platform, in another country, or while the platform's state is not known, there is nothing.
class ReceivingDutyLine extends ConsumerWidget {
  const ReceivingDutyLine({super.key, required this.countryCode, this.padding = EdgeInsets.zero});

  /// The country of the business.
  final String countryCode;

  /// The room around the line, taken only while it is there.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final missing = switch (ref.watch(eInvoiceStatusProvider)) {
      AsyncData(:final value) => receivingDutyUnmet(countryCode: countryCode, platformConfigured: value.configured),
      // whoever may not read the platform's state is told nothing about it
      _ => false,
    };
    if (!missing) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: InlineBanner(
        key: const ValueKey('receiving-duty-line'),
        icon: Icons.mark_email_unread_outlined,
        severity: InlineBannerSeverity.info,
        text: context.l10n.receivingDutyLine,
      ),
    );
  }
}
