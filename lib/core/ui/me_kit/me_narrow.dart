// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a page of Me is narrowed by: one choice among a few views, and the line of businesses, each in its own hue, that
// began in the calendar.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:schedule_board/schedule_board.dart' show FirstThatFits;

import '../../l10n/context_l10n.dart';
import '../../text/collation.dart';
import '../../theme/status_colors.dart';
import '../edge_fade_scroll.dart';
import 'me_menu.dart';
import 'me_source_chip.dart';
import 'me_tokens.dart';

/// What a page that is one view of several is given by the page around it: the name they share, and the choice among them.
typedef MeViewOf = ({String title, Widget choice});

/// One of the views of a [MeChoice].
typedef MeView<T> = ({T value, String label, Key key});

/// One view among a few: side by side where they have room, the chosen one with the others behind it where they have not.
class MeChoice<T extends Object> extends StatelessWidget {
  const MeChoice({super.key, required this.views, required this.chosen, required this.onChosen}) : _inOne = false;

  MeChoice._inOneButton(MeChoice<T> choice)
    : views = choice.views,
      chosen = choice.chosen,
      onChosen = choice.onChosen,
      _inOne = true,
      super(key: choice.key);

  final List<MeView<T>> views;
  final T chosen;
  final ValueChanged<T> onChosen;

  /// Whether it is the one button at every width.
  final bool _inOne;

  /// The same choice as the one button, for a line that has other things to say too.
  MeChoice<T> get inOneButton => MeChoice._inOneButton(this);

  @override
  Widget build(BuildContext context) {
    final button = MeMenu<T>(
      entries: [
        for (final view in views)
          MeMenuEntry(key: view.key, value: view.value, checked: view.value == chosen, child: Text(view.label)),
      ],
      onSelected: onChosen,
      button: (context, act) => OutlinedButton.icon(
        key: const ValueKey('me-choice-menu'),
        onPressed: act,
        iconAlignment: IconAlignment.end,
        icon: const Icon(Icons.expand_more_rounded),
        label: Text(
          views.firstWhere((view) => view.value == chosen).label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
    if (_inOne) return button;
    return FirstThatFits(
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
        button,
      ],
    );
  }
}

/// What a page is narrowed by: its [choice] of views, then its [line] of chips; under one another in a window that has no
/// room for both, and wherever something stands at the [end] of the first line: how what is left is ordered.
class MeNarrowing extends StatelessWidget {
  const MeNarrowing({super.key, required this.choice, this.line, this.end = const [], this.apart = false});

  final Widget choice;
  final Widget? line;

  /// What stands at the end of the line of the choice, from the way that says most to the one that takes least: the first
  /// that fits is taken. Where even the last does not fit beside the choice in one button, it stands under the choice.
  final List<Widget> end;

  /// Whether the line stands under the choice at every width, and the choice in one place: where something may stand at its
  /// end, or not, what a person has just tapped stays where it is.
  final bool apart;

  /// The room from which on both stand on one line.
  static const double _together = 720; // content-fit: the views take half of it and leave the other to several businesses

  static Widget _padded(Widget child) => Padding(
    padding: const EdgeInsetsDirectional.only(start: MeSpace.s4, end: MeSpace.s2),
    child: child,
  );

  static Widget _beside(Widget views, Widget end) => Row(
    children: [
      Expanded(child: Align(alignment: AlignmentDirectional.centerStart, child: views)),
      Padding(padding: const EdgeInsetsDirectional.only(end: MeSpace.s2), child: end),
    ],
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      final line = this.line, views = _padded(choice);
      final Widget first = end.isEmpty
          ? ConstrainedBox(
              constraints: BoxConstraints(minHeight: apart ? MeLayout.minTarget : 0),
              child: Align(alignment: AlignmentDirectional.centerStart, heightFactor: 1, child: views),
            )
          : FirstThatFits(
              children: [
                for (final end in end) _beside(views, end),
                if (choice case final MeChoice<Object> choice) _beside(_padded(choice.inOneButton), end.last),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [views, _padded(end.last)]),
              ],
            );
      if (line == null) return first;
      if (apart || end.isNotEmpty || room.maxWidth < _together) {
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
    final chip = _places[chosen].currentContext, shown = chip?.findRenderObject();
    if (chip == null || shown == null) return;
    // its own line alone: `Scrollable.ensureVisible` would ask the page around it to move as well
    final line = Scrollable.maybeOf(chip, axis: Axis.horizontal)?.position;
    if (line != null) {
      unawaited(line.ensureVisible(shown, alignment: 0.5, duration: at, curve: MeMotion.standardCurve));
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
    this.tests = const {},
    this.more = const [],
    this.all = true,
  });

  /// What the keys of its chips begin with: `<keys>-all`, `<keys>-<business>`.
  final String keys;

  /// The names of the businesses by their ids.
  final Map<String, String> businesses;

  /// The business the page is narrowed to; null for all of them.
  final String? chosen;
  final ValueChanged<String?> onChosen;

  /// The ids of those that hold test data.
  final Set<String> tests;
  final List<Widget> more;

  /// Whether the line begins with all of them together; false on a page that is always about one.
  final bool all;

  /// The chips of [businesses]: all of them first, then each by its name, so that they stand in one order on every page. A
  /// business of the [tests] holds test data: it has the sign and the colour of that in place of a hue, and says so.
  static List<Widget> chipsOf(
    BuildContext context, {
    required String keys,
    required Map<String, String> businesses,
    required String? chosen,
    required ValueChanged<String?> onChosen,
    Set<String> tests = const {},
  }) {
    final l10n = context.l10n, t = MeTokens.of(context);
    return [
      MeSourceChip(
        chipKey: ValueKey('$keys-all'),
        label: l10n.meCalendarAllBusinesses,
        icon: Icons.layers_outlined,
        selected: chosen == null,
        onSelected: () => onChosen(null),
      ),
      for (final MapEntry(key: id, value: name)
          in businesses.entries.toList()..sort((a, b) => compareNames(a.value, b.value)))
        if (tests.contains(id))
          MeSourceChip(
            chipKey: ValueKey('$keys-$id'),
            label: '$name · ${l10n.profilesPairDev}',
            icon: Icons.science_outlined,
            iconColor: AppEnvironmentColors.developmentOf(Theme.of(context).brightness),
            selected: chosen == id,
            onSelected: () => onChosen(id),
          )
        else
          MeSourceChip(
            chipKey: ValueKey('$keys-$id'),
            label: name,
            hue: t.sourceHueOf(id),
            selected: chosen == id,
            onSelected: () => onChosen(id),
          ),
    ];
  }

  /// What a line of [chips] keeps in sight when the businesses of [keys] stand on it after another choice: the last one
  /// chosen, which narrows most, unless that is "all".
  static int chosenOf(List<Widget> chips, {required String keys}) =>
      chips.lastIndexWhere((chip) => chip is MeSourceChip && chip.selected && chip.chipKey != ValueKey('$keys-all'));

  @override
  Widget build(BuildContext context) {
    final chips = chipsOf(
      context,
      keys: keys,
      businesses: businesses,
      tests: tests,
      chosen: chosen,
      onChosen: onChosen,
    ).skip(all ? 0 : 1).toList(); // "all of them" is the first
    return MeChipLine(
      label: context.l10n.meCalendarBusinessFilter,
      chosen: math.max(0, chosenOf(chips, keys: keys)),
      chips: [
        ...chips,
        if (more.isNotEmpty) const MeChipDivider(),
        ...more,
      ],
    );
  }
}
