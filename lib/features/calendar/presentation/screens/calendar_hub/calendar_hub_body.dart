// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The calendar hub's page below its view bar, apart from the hub's state: the controls above the feed, or beside it
// on a phone held sideways.
import 'package:flutter/material.dart';

import '../../../../../core/ui/app_frame.dart';
import '../../../../../core/ui/controls_feed_body.dart';

/// The hub's [controls] (the hint, the decisions, the selector, the filter chips) and its [feed].
class CalendarHubBody extends StatelessWidget {
  const CalendarHubBody({super.key, required this.controls, required this.feed});

  final List<Widget> controls;
  final Widget feed;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
        // #1183 — the split used to be for the views that carry a picker. Sideways, the AGENDA
        // needed it most: the view bar, the step bar and the filter chips are fixed rows, and on a
        // 360 dp-tall screen they left the feed four pixels less than it needed — a `RenderFlex
        // overflowed by 4.0 pixels` that nothing on screen explained. In the side panel those rows
        // scroll on their own and the feed gets the whole height.
        if (phoneLandscape(constraints)) {
          return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: (constraints.maxWidth * 0.42).clamp(300.0, 460.0),
              child: SingleChildScrollView(child: Column(children: controls)),
            ),
            const VerticalDivider(key: ValueKey('split-divider'), width: 1),
            Expanded(child: feed),
          ]);
        }
        return ControlsFeedBody(feed: feed, controls: controls);
      });
}
