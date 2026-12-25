// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3554 — Discover narrows by kind of business. The chips are the app's own
// catalogue, never the kinds the loaded results contain: a practice on a
// source's second page is still choosable. They sit above the results, so a
// chosen kind stays chosen while a listing loads, finds nothing or fails;
// "All kinds" is always the way back. No counts: a partly loaded listing
// cannot say how many there are.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/edge_fade_scroll.dart';
import '../../workspace/presentation/business_kind_names.dart';

/// The kinds of business as one row that scrolls sideways: every further kind
/// takes room from the row, none from the results below it.
class DiscoveryKindChips extends StatefulWidget {
  const DiscoveryKindChips({
    required this.selected,
    required this.onChanged,
    super.key,
  });

  /// The chosen kind code, or null for every kind.
  final String? selected;
  final ValueChanged<String?> onChanged;

  @override
  State<DiscoveryKindChips> createState() => _DiscoveryKindChipsState();
}

class _DiscoveryKindChipsState extends State<DiscoveryKindChips> {
  /// Where the chip of each kind stands in the row; null is "All kinds".
  final _places = {
    for (final code in [null, ...discoverableBusinessKinds]) code: GlobalKey(debugLabel: 'discovery-kind-$code'),
  };

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(DiscoveryKindChips old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _reveal();
  }

  /// Brings the chosen kind into the visible part of the row, as an address
  /// may name one further right; a chip in sight does not move. Only this row
  /// is moved, not what it stands in.
  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    final chip = _places[widget.selected]?.currentContext;
    final box = chip?.findRenderObject();
    if (chip == null || box == null) return;
    final row = Scrollable.of(chip).position;
    for (final edge in const [
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    ]) {
      unawaited(row.ensureVisible(box, alignmentPolicy: edge));
    }
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return EdgeFadeScroll(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          KeyedSubtree(
            key: _places[null],
            child: ChoiceChip(
              key: const ValueKey('directory-kind-all'),
              label: Text(l10n.discoveryKindAll),
              selected: widget.selected == null,
              onSelected: (_) => widget.onChanged(null),
            ),
          ),
          for (final code in discoverableBusinessKinds)
            if (businessKindChipLabel(l10n, code) case final label?)
              KeyedSubtree(
                key: _places[code],
                child: ChoiceChip(
                  key: ValueKey('directory-kind-$code'),
                  label: Text(label),
                  selected: widget.selected == code,
                  onSelected: (_) => widget.onChanged(code),
                ),
              ),
        ],
      ),
    );
  }
}
