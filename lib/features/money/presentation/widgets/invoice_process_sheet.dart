// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/kit/kit_metrics.dart';
import '../../../../core/ui/me_kit/me_face.dart';
import '../../../../core/ui/me_kit/me_peek.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../invoice_journey.dart';
import 'invoice_journey_view.dart';

/// #812 — "How invoicing works": the four steps of the journey, each with
/// what the WORKSPACE does and what the MEMBER does. One sheet for both
/// sides, reachable from the issuers' hub and from a member's Invoices
/// face, so the two never learn two different processes.
///
/// [fromMe] when a page of Me opens it, which speaks of a business; a business's own page keeps its own word for itself.
Future<void> showInvoiceProcessSheet(BuildContext context, {bool fromMe = false}) =>
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => _ProcessBody(fromMe: fromMe),
    );

/// The four steps with what each side does.
class _ProcessBody extends StatelessWidget {
  const _ProcessBody({required this.fromMe});

  /// Whether the words are those of Me.
  final bool fromMe;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final steps = <(InvoiceStep, IconData, String, String)>[
      (
        InvoiceStep.issued,
        Icons.receipt_long_outlined,
        l10n.journeyHowIssuedWorkspace,
        l10n.journeyHowIssuedMember,
      ),
      (
        InvoiceStep.payment,
        Icons.payments_outlined,
        l10n.journeyHowPaymentWorkspace,
        fromMe ? l10n.journeyHowInMePayment : l10n.journeyHowPaymentMember,
      ),
      (
        InvoiceStep.confirmation,
        Icons.fact_check_outlined,
        l10n.journeyHowConfirmationWorkspace,
        fromMe ? l10n.journeyHowInMeConfirmation : l10n.journeyHowConfirmationMember,
      ),
      (
        InvoiceStep.closed,
        Icons.inventory_2_outlined,
        l10n.journeyHowClosedWorkspace,
        l10n.journeyHowClosedMember,
      ),
    ];
    if (theme.extension<MeTokens>() != null) {
      return MeSheet(
        key: const ValueKey('invoice-process-sheet'),
        title: l10n.journeyHowTitle,
        about: Text(l10n.journeyHowIntro),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(MeSpace.s4, MeSpace.s2, MeSpace.s4, MeSpace.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final (i, step) in steps.indexed) _step(context, i, step, inMe: true)],
          ),
        ),
      );
    }
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        child: SingleChildScrollView(
          key: const ValueKey('invoice-process-sheet'),
          padding: const EdgeInsets.only(
            left: AppSpacing.xl,
            right: AppSpacing.xl,
            bottom: AppSpacing.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.journeyHowTitle,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                l10n.journeyHowIntro,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: AppSpacing.lg),
              for (final (i, step) in steps.indexed) _step(context, i, step, inMe: false),
            ],
          ),
        ),
      ),
    );
  }

  /// One step: its sign, its name and the two sides; [inMe] in Me's look.
  Widget _step(BuildContext context, int i, (InvoiceStep, IconData, String, String) of, {required bool inMe}) {
    final l10n = context.l10n, theme = Theme.of(context);
    final (step, icon, workspace, member) = of;
    return Padding(
      key: ValueKey('invoice-process-step-${step.name}'),
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (inMe)
            MeFace.sign(icon)
          else
            CircleAvatar(
              radius: 18,
              backgroundColor: theme.colorScheme.primaryContainer,
              foregroundColor: theme.colorScheme.onPrimaryContainer,
              child: Icon(icon, size: 20),
            ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${i + 1} · ${invoiceStepLabel(l10n, step)}',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                _Side(
                  label: fromMe ? l10n.journeyHowInMeBusiness : l10n.journeyHowWorkspaceLabel,
                  text: workspace,
                ),
                const SizedBox(height: AppSpacing.xs),
                _Side(
                  label: l10n.journeyHowMemberLabel,
                  text: member,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One side of a step: who, then what they do.
class _Side extends StatelessWidget {
  const _Side({required this.label, required this.text});

  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: AppSpacing.xxs),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: KitMetrics.hairline,
          ),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: AppRadius.smAll,
          ),
          child: Text(label, style: theme.textTheme.labelSmall),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
      ],
    );
  }
}
