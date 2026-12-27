// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The three steps of the books page, each with its state: beside the open step
// where there is room, above it on a phone.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../accounting_export_refusals.dart';

/// Where a step stands.
enum BookStepState { open, done, notNeeded }

/// The steps and, in the same view, the body of the [selected] one.
class BookStepsLayout extends StatelessWidget {
  const BookStepsLayout({
    super.key,
    required this.states,
    required this.selected,
    required this.onSelected,
    required this.child,
  });

  /// Where each step stands; one that could not be read has no state.
  final Map<BookStep, BookStepState> states;
  final BookStep selected;
  final ValueChanged<BookStep> onSelected;
  final Widget child;

  /// From this width on the steps stand beside the body.
  // content-fit: the steps, the gap and a body wide enough for a field
  static const _twoColumns = 600.0;

  /// The width of the steps beside the body.
  static const _stepsWidth = 240.0;

  Widget _tile(BuildContext context, BookStep step) {
    final l10n = context.l10n;
    final state = states[step];
    return ListTile(
      key: ValueKey('books-step-${step.name}'),
      selected: step == selected,
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      title: Text(switch (step) {
        BookStep.keeper => l10n.booksStepKeeper,
        BookStep.accounts => l10n.bookChartTabAccounts,
        BookStep.fees => l10n.booksStepFees,
        BookStep.export => l10n.booksStepExport,
      }),
      trailing: state == null ? null : StatusChip(
        key: ValueKey('books-step-${step.name}-${state.name}'),
        label: switch (state) {
          BookStepState.open => l10n.booksStepOpen,
          BookStepState.done => l10n.booksStepDone,
          BookStepState.notNeeded => l10n.booksStepNotNeeded,
        },
        tone: state == BookStepState.open ? StatusTone.warn : StatusTone.info,
      ),
      onTap: () => onSelected(step),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final steps = SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [for (final s in BookStep.values) _tile(context, s)]),
      );
      // content-fit: the list of steps and the open step side by side
      if (box.maxWidth >= _twoColumns) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: _stepsWidth, child: steps),
            const SizedBox(width: AppSpacing.lg),
            Expanded(child: child),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // a low window keeps most of its height for the step itself
          ConstrainedBox(constraints: BoxConstraints(maxHeight: box.maxHeight * 0.4), child: steps),
          const Divider(),
          Expanded(child: child),
        ],
      );
    },
  );
}
