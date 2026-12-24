// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a page of Me is narrowed by: one choice among a few views, and the line of businesses, each in its own hue, that
// began in the calendar.
import 'package:flutter/material.dart';
import 'package:schedule_board/schedule_board.dart' show FirstThatFits;

import '../../l10n/context_l10n.dart';
import '../edge_fade_scroll.dart';
import 'me_source_chip.dart';
import 'me_tokens.dart';

/// One of the views of a [MeChoice].
typedef MeView<T> = ({T value, String label, Key key});

/// One view among a few: side by side where they have room, the chosen one with the others behind it where they have not.
class MeChoice<T extends Object> extends StatelessWidget {
  const MeChoice({super.key, required this.views, required this.chosen, required this.onChosen});

  final List<MeView<T>> views;
  final T chosen;
  final ValueChanged<T> onChosen;

  @override
  Widget build(BuildContext context) => FirstThatFits(
    children: [
      SegmentedButton<T>(
        showSelectedIcon: false,
        segments: [
          for (final view in views) ButtonSegment(value: view.value, label: Text(view.label, key: view.key)),
        ],
        selected: {chosen},
        // recorder-key-exempt: each view names itself in the key of its words
        onSelectionChanged: (now) => onChosen(now.single),
      ),
      MenuAnchor(
        menuChildren: [
          for (final view in views)
            RadioMenuButton<T>(
              key: view.key,
              value: view.value,
              groupValue: chosen,
              // recorder-key-exempt: each view has its own key
              onChanged: (now) => now == null ? null : onChosen(now),
              child: Text(view.label),
            ),
        ],
        builder: (context, menu, _) => OutlinedButton.icon(
          key: const ValueKey('me-choice-menu'),
          onPressed: () => menu.isOpen ? menu.close() : menu.open(),
          iconAlignment: IconAlignment.end,
          icon: const Icon(Icons.expand_more_rounded),
          label: Text(
            views.firstWhere((view) => view.value == chosen).label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    ],
  );
}

/// The businesses a page is narrowed by, on one line that scrolls sideways, with [more] choices after them.
class MeBusinessLine extends StatelessWidget {
  const MeBusinessLine({
    super.key,
    required this.keys,
    required this.businesses,
    required this.chosen,
    required this.onChosen,
    this.before,
    this.more = const [],
  });

  /// What the keys of its chips begin with: `<keys>-all`, `<keys>-<business>`.
  final String keys;

  /// The names of the businesses by their ids.
  final Map<String, String> businesses;

  /// The business the page is narrowed to; null for all of them.
  final String? chosen;
  final ValueChanged<String?> onChosen;

  /// A choice that comes before the businesses, on the same line.
  final Widget? before;
  final List<Widget> more;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, t = MeTokens.of(context);
    const line = SizedBox(height: MeLayout.minTarget, child: VerticalDivider(width: 1));
    return Semantics(
      label: l10n.meCalendarBusinessFilter,
      container: true,
      child: EdgeFadeScroll(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4, vertical: MeSpace.s1),
          child: Row(
            spacing: MeSpace.s2,
            children: [
              if (before case final before?) ...[before, line],
              MeSourceChip(
                chipKey: ValueKey('$keys-all'),
                label: l10n.meCalendarAllBusinesses,
                icon: Icons.layers_outlined,
                selected: chosen == null,
                onSelected: () => onChosen(null),
              ),
              for (final MapEntry(key: id, value: name) in businesses.entries)
                MeSourceChip(
                  chipKey: ValueKey('$keys-$id'),
                  label: name,
                  hue: t.sourceHueOf(id),
                  selected: chosen == id,
                  onSelected: () => onChosen(id),
                ),
              if (more.isNotEmpty) line,
              ...more,
            ],
          ),
        ),
      ),
    );
  }
}
