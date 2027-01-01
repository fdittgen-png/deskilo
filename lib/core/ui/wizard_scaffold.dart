// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #872 — ONE wizard idiom for every guided invoicing flow: numbered
// steps across the top (done ✓ / current / ahead), the step's own
// content in the middle, Back · «i / n» · Next (or Finish) at the foot.
// The month-close wizard (#827), the settlement (#804/#831) and the
// expense repartition (#828) all run inside this scaffold, so a person
// learns the shape once. Steps own their content; this owns the chrome.
import 'package:flutter/material.dart';

import '../l10n/context_l10n.dart';
import '../looking_around/look_environment.dart';
import '../motion/motion.dart';
import '../theme/app_spacing.dart';
import 'adaptive/window_class.dart';
import 'edge_fade_scroll.dart';
import 'kit/page_bar.dart';
import 'motion.dart';
import 'wizard_form_layout.dart';
import 'wizard_progress.dart';

/// One step: a stable [name] (keys `wizard-step-<name>`) and its label.
typedef WizardStepSpec = ({String name, String label});

class WizardScaffold extends StatelessWidget {
  const WizardScaffold({
    super.key,
    required this.title,
    required this.steps,
    required this.index,
    required this.body,
    this.onStepTap,
    this.onBack,
    this.onNext,
    this.nextEnabled = true,
    this.onFinish,
    this.finishLabel,
    this.finishKey,
    this.finishEnabled = true,
    this.actions = const [],
    this.leading,
    this.scrollForm = false,
    this.stepStates,
    this.stepsCounted,
    this.animateStep = false,
    this.busy = false,
    this.status,
    this.formMaxWidth = WizardFormLayout.shortFormWidth,
  });

  final String title;
  final List<WizardStepSpec> steps;
  final int index;
  final Widget body;

  /// Jump to a step from its chip; null keeps the chips passive.
  final ValueChanged<int>? onStepTap;
  final VoidCallback? onBack;
  final VoidCallback? onNext;
  final bool nextEnabled;

  /// Shown on the last step in place of Next. Null when the last step
  /// carries its own closing action (the month-close summary does).
  final VoidCallback? onFinish;
  final String? finishLabel;
  final Key? finishKey;
  final bool finishEnabled;
  final List<Widget> actions;
  final Widget? leading;

  /// Opt-in: the frame owns scrolling/insets for a non-scrollable form.
  final bool scrollForm;
  final List<WizardStepState>? stepStates;

  /// Whether the number of steps is known, where the answers decide it; null in a flow of fixed steps ([wizardPlaceText]).
  final bool? stepsCounted;
  final bool animateStep;
  final bool busy;
  final Widget? status;
  final double formMaxWidth;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final last = index >= steps.length - 1;
    final content = animateStep
        ? FadeInOnChange(changeKey: steps[index].name,
            duration: AppMotion.viewSwitch, child: body) : body;
    final header = stepStates != null
        ? WizardProgress(steps: steps, states: stepStates!, index: index,
            onStepTap: onStepTap, stepsCounted: stepsCounted)
        : LayoutBuilder(builder: (context, box) {
      if (scrollForm && (WindowClass.ofWidth(box.maxWidth) == WindowClass.compact ||
          MediaQuery.textScalerOf(context).scale(1) > 1.3)) {
        return Padding(padding: AppSpacing.lgAll,
          child: Semantics(header: true, child: Text(steps[index].label,
            style: theme.textTheme.titleMedium)));
      }
      return SizedBox(
            height: 56,
            child: EdgeFadeScroll(
              // #3947 — each step 48 high in the bar, on every platform.
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md, vertical: AppSpacing.xs),
              child: Row(children: [
                for (final (i, step) in steps.indexed)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.xs),
                    child: ChoiceChip(
                      key: ValueKey('wizard-step-${step.name}'),
                      // #1191/#1192 — no checkmark: it would land ON the
                      // avatar, and the avatar IS the state here.
                      showCheckmark: false,
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      visualDensity: VisualDensity.standard,
                      avatar: i < index
                          ? const Icon(Icons.check, size: 16)
                          : CircleAvatar(
                              radius: 9,
                              backgroundColor: i == index
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.surfaceContainerHighest,
                              child: Text((i + 1).toString(),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: i == index
                                        ? theme.colorScheme.onPrimary
                                        : null,
                                  )),
                            ),
                      label: Text(step.label),
                      selected: i == index,
                      onSelected:
                          onStepTap == null ? null : (_) => onStepTap!(i),
                    ),
                  ),
              ]),
            ),
          );
    });
    final footer = SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.md),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.sm,
                children: [
                if (last) const LookOnlyNote(),
                TextButton.icon(
                  key: const ValueKey('wizard-back'),
                  icon: const Icon(Icons.chevron_left),
                  label: Text(l10n.wizardBack),
                  onPressed: index == 0 ? null : onBack,
                ),
                Text(wizardPlaceText(l10n, index, steps.length, counted: stepsCounted),
                    style: theme.textTheme.labelMedium),
                if (!last)
                  FilledButton.icon(
                    key: const ValueKey('wizard-next'),
                    // #1192 — the arrow points the way it goes, AFTER the
                    // word. `Back ‹` already reads correctly.
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.chevron_right),
                    label: Text(l10n.wizardNext),
                    onPressed: nextEnabled ? onNext : null,
                  )
                else if (onFinish != null)
                  FilledButton.icon(
                    key: finishKey ?? const ValueKey('wizard-finish'),
                    icon: SizedBox(width: 24, height: 24, child: busy
                        ? CircularProgressIndicator(strokeWidth: 2,
                            semanticsLabel: l10n.wizardSubmitting)
                        : const Icon(Icons.check)),
                    label: Text(finishLabel ?? (l10n.wizardFinish)),
                    onPressed: finishEnabled ? onFinish : null,
                  ),
              ]),
            ),
          );
    return Scaffold(
      appBar: pageBar(context, title: title, actions: actions, leading: leading),
      body: scrollForm
          ? WizardFormLayout(header: header, footer: footer,
              maxWidth: formMaxWidth, child: status == null ? content : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [status!, content]))
          : Column(children: [
              header,
              Expanded(child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                child: content,
              )),
              footer,
            ]),
    );
  }
}
