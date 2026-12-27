// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The step of the books about the fees of the payment providers: one line per provider with what was chosen for it, which opens
// the choice.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors_money.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/help_row.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../providers/provider_fee_providers.dart';
import '../payment_provider_labels.dart';
import 'provider_fee_task.dart';

/// The providers of [workspaceId] and how the fee of each is taxed.
class BookFeesStep extends ConsumerWidget {
  const BookFeesStep({super.key, required this.workspaceId, required this.chargesVat});

  final String workspaceId;

  /// Whether the business charges VAT today: without it every fee is an expense, whatever is chosen.
  final bool chargesVat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AsyncReadBody<ProviderFeeSetup>(
      value: ref.watch(providerFeesProvider(workspaceId)),
      onRetry: () => ref.invalidate(providerFeesProvider(workspaceId)),
      retryKey: const ValueKey('provider-fees-retry'),
      data: (setup) => ListView(
        children: [
          HelpRow(
            title: l10n.booksStepFees,
            topic: l10n.booksStepFees,
            anchor: MoneyHelpAnchor.moneyProviderFees,
            contentPadding: EdgeInsets.zero,
          ),
          if (setup.providers.isEmpty)
            Text(l10n.providerFeesNone, key: const ValueKey('provider-fees-none'))
          else ...[
            Text(l10n.providerFeesIntro),
            if (!chargesVat) ...[
              const FormGap(),
              InlineBanner(
                key: const ValueKey('provider-fees-no-vat'),
                icon: Icons.info_outline,
                severity: InlineBannerSeverity.info,
                text: l10n.providerFeesNoVat,
              ),
            ],
            const FormGap(),
            for (final fees in setup.providers) _ProviderLine(workspaceId: workspaceId, fees: fees, setup: setup),
          ],
        ],
      ),
    );
  }
}

/// One provider with the latest choice; it opens the task that changes it.
class _ProviderLine extends StatelessWidget {
  const _ProviderLine({required this.workspaceId, required this.fees, required this.setup});

  final String workspaceId;
  final ProviderFees fees;
  final ProviderFeeSetup setup;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = fees.provider;
    final choice = fees.choices.firstOrNull;
    return ListTile(
      key: ValueKey('provider-fees-${fees.wire}'),
      contentPadding: EdgeInsets.zero,
      title: Text(provider == null ? fees.wire : paymentProviderLabel(l10n, provider)),
      subtitle: Text(
        choice == null
            ? l10n.providerFeeNotChosen
            : l10n.providerFeeChoice(
                providerFeeKindLabel(l10n, choice.kind),
                appFormatOf(context).shortDate(choice.from),
              ),
      ),
      trailing: choice == null
          ? StatusChip(
              key: ValueKey('provider-fees-${fees.wire}-open'),
              label: l10n.booksStepOpen,
              tone: StatusTone.warn,
            )
          : const Icon(Icons.chevron_right),
      // a provider this build does not know is shown, and changed in a newer one
      onTap: provider == null
          ? null
          : () => showTask<bool>(
              context,
              size: TaskSize.standard,
              builder: (_) => ProviderFeeTask(
                workspaceId: workspaceId,
                provider: provider,
                choices: fees.choices,
                firstOpenDay: setup.firstOpenDay,
              ),
            ),
    );
  }
}
