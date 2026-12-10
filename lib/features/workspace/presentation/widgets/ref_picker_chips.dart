// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the reference picker's chips (#842): the one-tap choices of its main facet, and the filters in force, each
// removable where it is shown.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/workspace_currency.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/edge_fade_scroll.dart';
import 'ref_picker_filter.dart';
import 'ref_picker_sheet.dart' show RefCandidate;

/// "All · Open · Paid …": one tap narrows by the main facet, each chip with
/// the count it would leave.
class RefQuickChips extends StatelessWidget {
  const RefQuickChips({
    super.key,
    required this.keyPrefix,
    required this.facet,
    required this.all,
    required this.filter,
    required this.onChanged,
  });

  final String keyPrefix;
  final RefFacet facet;
  final List<RefCandidate> all;
  final RefFilter filter;
  final ValueChanged<RefFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final options = refFacetOptions(all, filter, facet.key);
    if (options.length < 2 &&
        (filter.selected[facet.key] ?? const {}).isEmpty) {
      return const SizedBox.shrink();
    }
    final chosen = filter.selected[facet.key] ?? const <String>{};
    final total = applyRefFilter(all, filter, ignoreFacet: facet.key).length;
    return SizedBox(
      height: 48,
      child: EdgeFadeScroll.around(
        builder: (context, controller) => ListView(
          controller: controller,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          children: [
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: ChoiceChip(
                key: Key('$keyPrefix-quick-all'),
                label: Text('${l10n.refFilterAll} · $total'),
                selected: chosen.isEmpty,
                onSelected: (_) => onChanged(filter.cleared(facet.key)),
              ),
            ),
            for (final o in options)
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.sm),
                child: ChoiceChip(
                  key: Key('$keyPrefix-quick-${o.value.id}'),
                  label: Text('${o.value.label} · ${o.count}'),
                  selected: chosen.contains(o.value.id),
                  onSelected: (_) =>
                      onChanged(filter.toggled(facet, o.value.id)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The advanced choices that are on, each removable with one tap.
class RefActiveChips extends StatelessWidget {
  const RefActiveChips({
    super.key,
    required this.keyPrefix,
    required this.facets,
    required this.all,
    required this.filter,
    required this.skip,
    required this.formatAmount,
    required this.onChanged,
  });

  final String keyPrefix;
  final List<RefFacet> facets;
  final List<RefCandidate> all;
  final RefFilter filter;
  final String? skip;
  final String Function(int cents)? formatAmount;
  final ValueChanged<RefFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final chips = <Widget>[];
    for (final facet in facets) {
      if (facet.key == skip) continue;
      final chosen = filter.selected[facet.key] ?? const <String>{};
      if (chosen.isEmpty) continue;
      final options = refFacetOptions(all, filter, facet.key);
      for (final id in chosen) {
        final label =
            options.where((o) => o.value.id == id).firstOrNull?.value.label ??
            id;
        chips.add(
          InputChip(
            key: Key('$keyPrefix-active-${facet.key}-$id'),
            label: Text(label),
            onDeleted: () => onChanged(filter.toggled(facet, id)),
          ),
        );
      }
    }
    if (filter.hasAmount) {
      final fmt = formatAmount ??
          (c) => minorToText(c, WorkspaceCurrency.code); // #2385
      final lo = filter.minCents == null ? '' : fmt(filter.minCents!);
      final hi = filter.maxCents == null ? '' : fmt(filter.maxCents!);
      chips.add(
        InputChip(
          key: Key('$keyPrefix-active-amount'),
          avatar: const Icon(Icons.payments_outlined, size: 18),
          label: Text(l10n.refFilterAmountRange(lo, hi)),
          onDeleted: () => onChanged(filter.copyWith(clearAmount: true)),
        ),
      );
    }
    if (chips.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: Wrap(spacing: 8, runSpacing: 4, children: chips),
    );
  }
}
