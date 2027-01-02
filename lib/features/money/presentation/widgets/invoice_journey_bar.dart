// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The four steps of an invoice as they are drawn: a bar where their names fit, a list where they do not.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../invoice_journey.dart';

/// The name of [step].
String invoiceStepLabel(AppLocalizations l10n, InvoiceStep step) =>
    switch (step) {
      InvoiceStep.issued => l10n.journeyStepIssued,
      InvoiceStep.payment => l10n.eventTypePayment,
      InvoiceStep.confirmation =>
        l10n.journeyStepConfirmation,
      InvoiceStep.closed => l10n.journeyStepClosed,
    };

String _stepStateLabel(AppLocalizations l10n, InvoiceStepState state) =>
    switch (state) {
      InvoiceStepState.done => l10n.journeyStateDone,
      InvoiceStepState.current => l10n.journeyStateCurrent,
      InvoiceStepState.todo => l10n.journeyStateUpcoming,
      InvoiceStepState.cancelled => l10n.journeyStateCancelled,
    };

/// The four steps as a bar: a dot per step joined by a line, done steps
/// filled, the current one ringed, the closed step of an erroneous
/// invoice crossed. Labels under the dots so the bar reads without a
/// legend. Where a word of a step is wider than a quarter of the card, the
/// steps stand one under the other, each beside its dot.
class InvoiceJourneyBar extends StatelessWidget {
  const InvoiceJourneyBar({super.key, required this.journey});

  final InvoiceJourney journey;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final steps = journey.steps;
    Widget label(InvoiceStep step) => Text(
      invoiceStepLabel(l10n, step),
      key: ValueKey('invoice-journey-step-${step.name}'),
      style: _labelStyle(context, steps[step]!),
      textAlign: TextAlign.center,
    );
    return Semantics(
      label: [
        for (final step in InvoiceStep.values)
          l10n.labelWithValue(invoiceStepLabel(l10n, step), _stepStateLabel(l10n, steps[step]!)),
      ].join(', '),
      // #3285 — fits a phone: four columns, labels wrap, no sideways scroll.
      child: LayoutBuilder(builder: (context, box) => !_wordsFit(context, box.maxWidth / InvoiceStep.values.length)
          ? Column(
        key: const ValueKey('invoice-journey-bar'),
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.xs,
        children: [
          for (final step in InvoiceStep.values)
            Row(
              spacing: AppSpacing.sm,
              children: [_Dot(state: steps[step]!), Flexible(child: label(step))],
            ),
        ],
      )
          : Row(
        key: const ValueKey('invoice-journey-bar'),
        children: [
          for (final (i, step) in InvoiceStep.values.indexed)
            Expanded(
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: i == 0
                            ? const SizedBox.shrink()
                            : _connector(scheme, steps[step]!),
                      ),
                      _Dot(state: steps[step]!),
                      Expanded(
                        child: i == InvoiceStep.values.length - 1
                            ? const SizedBox.shrink()
                            : _connector(
                                scheme,
                                steps[InvoiceStep.values[i + 1]]!,
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  label(step),
                ],
              ),
            ),
        ],
      )),
    );
  }

  /// How the name of a step in [state] is written.
  TextStyle? _labelStyle(BuildContext context, InvoiceStepState state) {
    final scheme = Theme.of(context).colorScheme;
    return Theme.of(context).textTheme.labelSmall?.copyWith(
      color: switch (state) {
        InvoiceStepState.current => scheme.primary,
        InvoiceStepState.cancelled => scheme.error,
        InvoiceStepState.done => scheme.onSurface,
        InvoiceStepState.todo => scheme.outline,
      },
      fontWeight: state == InvoiceStepState.current ? FontWeight.bold : null,
    );
  }

  /// Whether the longest word of each step is whole in [width], at the reader's text size.
  bool _wordsFit(BuildContext context, double width) {
    for (final step in InvoiceStep.values) {
      final painter = TextPainter(
        text: TextSpan(
          text: invoiceStepLabel(context.l10n, step),
          style: DefaultTextStyle.of(context).style.merge(_labelStyle(context, journey.steps[step]!)),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final widest = painter.minIntrinsicWidth;
      painter.dispose();
      if (widest > width) return false;
    }
    return true;
  }

  /// The line INTO a step takes that step's colour: reached steps draw a
  /// solid line, the rest a faint one.
  Widget _connector(ColorScheme scheme, InvoiceStepState into) => Container(
        height: 2,
        color: switch (into) {
          InvoiceStepState.done || InvoiceStepState.current => scheme.primary,
          InvoiceStepState.cancelled => scheme.error,
          InvoiceStepState.todo => scheme.outlineVariant,
        },
      );
}

/// The mark of a step: done, where the invoice stands now, still to come, or cancelled.
class _Dot extends StatelessWidget {
  const _Dot({required this.state});

  final InvoiceStepState state;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const size = 18.0;
    return switch (state) {
      InvoiceStepState.done => Icon(
          Icons.check_circle,
          size: size,
          color: scheme.primary,
        ),
      InvoiceStepState.current => Icon(
          Icons.radio_button_checked,
          size: size,
          color: scheme.primary,
        ),
      InvoiceStepState.cancelled => Icon(
          Icons.cancel,
          size: size,
          color: scheme.error,
        ),
      InvoiceStepState.todo => Icon(
          Icons.radio_button_unchecked,
          size: size,
          color: scheme.outline,
        ),
    };
  }
}
