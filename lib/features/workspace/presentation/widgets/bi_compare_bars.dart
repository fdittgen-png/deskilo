// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- how now compares with the past on the Business analytics dashboard (bi_charts.dart re-exports it): the
// change as an arrow, a colour and words, and the bars with their value written on each -- never colour alone.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/status_colors.dart';
import '../../domain/bi_analysis.dart';
import '../../domain/bi_query.dart';

/// "▲ +12.5 %", "▼ −3 %", "● flat": the change as an arrow, a colour and
/// words — never colour alone.
class BiDeltaChip extends StatelessWidget {
  const BiDeltaChip({
    super.key,
    required this.direction,
    required this.label,
    this.semanticsPrefix,
  });

  final BiDirection direction;
  final String label;
  final String? semanticsPrefix;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, color) = switch (direction) {
      BiDirection.up => (
        Icons.arrow_upward_rounded,
        AppStatusColors.successTextOf(scheme.brightness),
      ),
      BiDirection.down => (Icons.arrow_downward_rounded, scheme.error),
      BiDirection.flat => (Icons.trending_flat_rounded, scheme.onSurfaceVariant),
      BiDirection.unknown => (Icons.remove_rounded, scheme.onSurfaceVariant),
    };
    return Semantics(
      label: [?semanticsPrefix, label].join(' '),
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: AppRadius.mdAll,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(label, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// How now compares with the past: one bar for the current period, the
/// one before it and the same one a year ago, each with its value and, for
/// the past ones, the change that led to now.
class BiCompareBars extends StatelessWidget {
  const BiCompareBars({
    super.key,
    required this.bars,
    required this.format,
    required this.periodLabel,
    required this.kindLabel,
    required this.changeLabel,
    required this.direction,
    required this.standingLabel,
    required this.noDataLabel,
  });

  final List<BiComparisonBar> bars;
  final String Function(num value) format;
  final String Function(BiPeriod period) periodLabel;
  final String Function(BiBarKind kind) kindLabel;

  /// The change from [bar] to the current period, or null for the current.
  final String? Function(BiComparisonBar bar) changeLabel;
  final BiDirection Function(BiComparisonBar bar) direction;

  /// What stands beside a figure that is not final; null beside one that is.
  final String? Function(BiStanding standing) standingLabel;
  final String noDataLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final top = bars
        .map((b) => b.value?.abs().toDouble() ?? 0)
        .fold<double>(0, math.max);
    return Column(
      key: const ValueKey('bi-compare'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final bar in bars)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Semantics(
              container: true,
              excludeSemantics: true,
              label: [
                kindLabel(bar.kind),
                periodLabel(bar.period),
                if (bar.value == null) noDataLabel else format(bar.value!),
                ?standingLabel(bar.standing),
                ?changeLabel(bar),
              ].join(', '),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${kindLabel(bar.kind)} · ${periodLabel(bar.period)}',
                        style: text.labelLarge,
                      ),
                      Text(
                        bar.value == null
                            ? noDataLabel
                            : [format(bar.value!), ?standingLabel(bar.standing)].join(' · '),
                        key: ValueKey('bi-compare-${bar.kind.name}'),
                      ),
                      if (changeLabel(bar) case final c?)
                        BiDeltaChip(direction: direction(bar), label: c),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  ClipRRect(
                    borderRadius: AppRadius.smAll,
                    child: SizedBox(
                      height: 14,
                      child: LayoutBuilder(
                        builder: (context, box) {
                          final f = bar.value == null || top == 0
                              ? 0.0
                              : (bar.value!.abs() / top).clamp(0.0, 1.0);
                          return Stack(
                            children: [
                              Positioned.fill(
                                child: ColoredBox(color: scheme.surfaceContainerHighest),
                              ),
                              Positioned(
                                left: 0,
                                top: 0,
                                bottom: 0,
                                width: box.maxWidth * f,
                                child: ColoredBox(
                                  color: bar.kind == BiBarKind.current
                                      ? scheme.primary
                                      : scheme.outline,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
