// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/policy_read.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/kit/read_only_chip.dart';
import '../../domain/billing_rules.dart';
import '../../domain/invoicing_wizard.dart';
import '../../providers/invoicing_wizard_providers.dart';
import '../../providers/money_providers.dart';
import '../widgets/wizard_context.dart';
import '../widgets/wizard_scaffold.dart';
import '../widgets/wizard_steps_issue.dart';
import '../widgets/wizard_steps_payments.dart';

/// #827 — the invoicing wizard (`/invoicing/wizard`): ONE guided process
/// for the person who does the money — issue, send, remind, register
/// and validate payments, match, close, summarise — with a step rail
/// that shows where they are and what each step holds.
class InvoicingWizardScreen extends ConsumerStatefulWidget {
  const InvoicingWizardScreen({super.key, this.initialRun});

  /// The run to open on; null lets the date decide.
  final WizardRun? initialRun;

  @override
  ConsumerState<InvoicingWizardScreen> createState() =>
      _InvoicingWizardScreenState();
}

class _InvoicingWizardScreenState extends ConsumerState<InvoicingWizardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // #3742 — the run is suggested from the business's own rules, read;
      // when they cannot be read, the wizard says so instead of guessing.
      final BillingRules rules;
      try {
        rules = await readPolicy(ref, billingRulesProvider, billingRulesProvider.future);
      } on Object catch (e, st) {
        TraceLogger.instance.error('money', 'billing rules read failed',
            error: e, stackTrace: st);
        if (mounted) AppSnack.error(context, context.l10n.readStateFailed);
        return;
      }
      if (!mounted) return;
      final now = ref.read(clockProvider).now();
      ref
          .read(invoicingWizardControllerProvider.notifier)
          .start(widget.initialRun ?? suggestedRun(now, rules));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(invoicingWizardControllerProvider);
    final controller = ref.read(invoicingWizardControllerProvider.notifier);
    final wiz = WizardContext.of(ref, state);
    const steps = WizardStep.values;
    final index = steps.indexOf(state.step);
    final body = switch (state.step) {
      WizardStep.review => WizardReviewStep(wiz),
      WizardStep.issue => WizardIssueStep(wiz),
      WizardStep.send => WizardSendStep(wiz),
      WizardStep.remind => WizardRemindStep(wiz),
      WizardStep.payments => WizardPaymentsStep(wiz),
      WizardStep.match => WizardMatchStep(wiz),
      WizardStep.close => WizardCloseStep(wiz),
      WizardStep.summary => WizardSummaryStep(wiz),
    };
    return WizardScaffold(
      key: const ValueKey('invoicing-wizard'),
      title: l10n.wizardTitle,
      steps: [
        for (final step in steps)
          (name: step.name, label: wizardStepLabel(l10n, step)),
      ],
      index: index,
      body: body,
      onStepTap: (i) => controller.goTo(steps[i]),
      onBack: controller.back,
      onNext: controller.next,
      // The summary step carries its own Finish.
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: AppSpacing.md),
          child: Center(
            child: ReadOnlyChip(
              key: const ValueKey('wizard-run-chip'),
              label: wizardRunLabel(l10n, state.run),
              compact: true,
            ),
          ),
        ),
      ],
    );
  }
}
