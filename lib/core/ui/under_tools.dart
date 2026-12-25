// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The frame of a page that shows things by their time: one line of tools, what is said under it, a thin line while its
// things are read again, and the things themselves. The calendars of the app and the pages of Me stand in it, so that a
// person finds the same thing in the same place whatever they look at.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:schedule_board/schedule_board.dart' show Growing;

import '../theme/app_spacing.dart';

/// [child] under its [tools]. These never take more than their share of the height and are scrolled where they are longer: a
/// message, a list of decisions. In a short window, a phone held sideways or one with its keyboard open, they make room
/// while the page is scrolled down and come back on the way up.
class UnderTools extends StatefulWidget {
  const UnderTools({
    required this.tools,
    required this.child,
    this.tip,
    this.said = const [],
    this.reading = false,
    this.stays = false,
    super.key,
  });

  final Widget tools;

  /// A help about the page, where the window has the height for it.
  final Widget? tip;

  /// What stands under the tools: what the page is narrowed by, what could not be read.
  final List<Widget> said;

  /// Whether what is shown is being read again: it stays where it is, and a thin line says so.
  final bool reading;

  /// Whether something is said that has to be seen.
  final bool stays;
  final Widget child;

  @override
  State<UnderTools> createState() => _UnderToolsState();
}

class _UnderToolsState extends State<UnderTools> {
  static const double _short = 360;
  static const double _share = 0.6;

  bool _scrolledDown = false;

  bool _follow(UserScrollNotification scroll) {
    if (scroll.metrics.axis == Axis.vertical && scroll.direction != ScrollDirection.idle) {
      final down = scroll.direction == ScrollDirection.reverse;
      if (down != _scrolledDown) setState(() => _scrolledDown = down);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      final short = room.maxHeight < _short, aside = short && _scrolledDown && !widget.stays;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            // outside the motion, which holds an earlier height for a moment: a phone that is turned
            constraints: BoxConstraints(maxHeight: room.maxHeight * _share),
            child: Growing(
              child: aside
                  ? const SizedBox(width: double.infinity)
                  : SingleChildScrollView(
                      primary: false,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          widget.tools,
                          if (!short) ?widget.tip,
                          ...widget.said,
                          _Reading(on: widget.reading),
                        ],
                      ),
                    ),
            ),
          ),
          Expanded(
            child: NotificationListener<UserScrollNotification>(onNotification: _follow, child: widget.child),
          ),
        ],
      );
    },
  );
}

/// The thin line of a second reading. It keeps its height, so that nothing on the page moves when it comes and goes.
class _Reading extends StatelessWidget {
  const _Reading({required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: AppSpacing.xxs,
    child: on
        ? LinearProgressIndicator(semanticsLabel: MaterialLocalizations.of(context).refreshIndicatorSemanticLabel)
        : null,
  );
}
