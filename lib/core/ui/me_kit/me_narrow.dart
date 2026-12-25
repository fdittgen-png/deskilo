// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a page of Me is narrowed by: one choice among a few views, and the line of businesses, each in its own hue, that
// began in the calendar.
import 'dart:async';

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

/// What a page is narrowed by: its [choice] of views, then its [line] of chips; under one another in a window that has no
/// room for both, and wherever something stands at the [end] of the first line: how what is left is ordered.
class MeNarrowing extends StatelessWidget {
  const MeNarrowing({super.key, required this.choice, this.line, this.end = const []});

  final Widget choice;
  final Widget? line;

  /// What stands at the end of the line of the choice, from the way that says most to the one that takes least: the first
  /// that fits is taken.
  final List<Widget> end;

  /// The room from which on both stand on one line.
  static const double _together = 720;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      final line = this.line;
      final views = Padding(
        padding: const EdgeInsetsDirectional.only(start: MeSpace.s4, end: MeSpace.s2),
        child: choice,
      );
      final Widget first = end.isEmpty
          ? Align(alignment: AlignmentDirectional.centerStart, child: views)
          : FirstThatFits(
              children: [
                for (final end in end)
                  Row(
                    children: [
                      Expanded(child: Align(alignment: AlignmentDirectional.centerStart, child: views)),
                      Padding(padding: const EdgeInsetsDirectional.only(end: MeSpace.s2), child: end),
                    ],
                  ),
              ],
            );
      if (line == null) return first;
      if (end.isNotEmpty || room.maxWidth < _together) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [first, line]);
      }
      return Row(
        children: [
          // no wider than its views: the businesses have the rest
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: room.maxWidth / 2),
            child: IntrinsicWidth(child: views),
          ),
          const SizedBox(height: MeSpace.s6, child: VerticalDivider(width: 1)),
          Expanded(child: line),
        ],
      );
    },
  );
}

/// A line of chips that scrolls sideways, named by [label] for a screen reader. The [chosen] one is kept in sight, so that a
/// page always says what it is narrowed by.
class MeChipLine extends StatefulWidget {
  const MeChipLine({super.key, required this.label, required this.chips, this.chosen});

  final String label;
  final List<Widget> chips;

  /// The place of the chosen chip among [chips].
  final int? chosen;

  @override
  State<MeChipLine> createState() => _MeChipLineState();
}

class _MeChipLineState extends State<MeChipLine> {
  /// Where each chip stands, by its place in the line.
  final _places = <GlobalKey>[];

  @override
  void initState() {
    super.initState();
    _show(at: Duration.zero);
  }

  @override
  void didUpdateWidget(MeChipLine old) {
    super.didUpdateWidget(old);
    if (widget.chosen != old.chosen) _show(at: MeMotion.standardOf(context));
  }

  void _show({required Duration at}) => WidgetsBinding.instance.addPostFrameCallback((_) {
    final chosen = widget.chosen;
    if (!mounted || chosen == null || chosen >= _places.length) return;
    if (_places[chosen].currentContext case final chip?) {
      unawaited(Scrollable.ensureVisible(chip, alignment: 0.5, duration: at, curve: MeMotion.standardCurve));
    }
  });

  @override
  Widget build(BuildContext context) {
    while (_places.length < widget.chips.length) {
      _places.add(GlobalKey());
    }
    return Semantics(
      label: widget.label,
      container: true,
      child: EdgeFadeScroll(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4, vertical: MeSpace.s1),
          child: Row(
            spacing: MeSpace.s2,
            children: [for (final (i, chip) in widget.chips.indexed) KeyedSubtree(key: _places[i], child: chip)],
          ),
        ),
      ),
    );
  }
}

/// What stands between two kinds of chips on one line.
class MeChipDivider extends StatelessWidget {
  const MeChipDivider({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox(height: MeSpace.s6, child: VerticalDivider(width: 1));
}

/// The businesses a page is narrowed by, on one line that scrolls sideways, with [more] choices after them.
class MeBusinessLine extends StatelessWidget {
  const MeBusinessLine({
    super.key,
    required this.keys,
    required this.businesses,
    required this.chosen,
    required this.onChosen,
    this.more = const [],
  });

  /// What the keys of its chips begin with: `<keys>-all`, `<keys>-<business>`.
  final String keys;

  /// The names of the businesses by their ids.
  final Map<String, String> businesses;

  /// The business the page is narrowed to; null for all of them.
  final String? chosen;
  final ValueChanged<String?> onChosen;
  final List<Widget> more;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, t = MeTokens.of(context), ids = businesses.keys.toList();
    return MeChipLine(
      label: l10n.meCalendarBusinessFilter,
      chosen: chosen == null ? 0 : ids.indexOf(chosen!) + 1,
      chips: [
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
        if (more.isNotEmpty) const MeChipDivider(),
        ...more,
      ],
    );
  }
}
