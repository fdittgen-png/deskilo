// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 1 -- the header of a record pane: the record shown beside a list on the desk (a member, a booking, an
// order), or alone on a phone. One header for every pane, beside `ListDetailScaffold`, never an `AppBar` built per
// pane: the record's name on one line, its own actions, and the close of the pane where it has one -- never a back
// arrow beside a close.
import 'package:flutter/material.dart';

import 'bar_title.dart';
import 'skeleton.dart';

/// The header of a pane showing the record named [title]. [onClose] closes the pane (the desk); null when the pane is
/// a page of its own and its route gives the way back. [actions] come before the close; [bottom] holds the record's
/// tabs.
PreferredSizeWidget recordPaneBar(
  BuildContext context, {
  required String title,
  VoidCallback? onClose,
  Key closeKey = const ValueKey('record-pane-close'),
  List<Widget> actions = const [],
  PreferredSizeWidget? bottom,
}) => titledRecordPaneBar(
  context,
  title: BarTitle(title),
  onClose: onClose,
  closeKey: closeKey,
  actions: actions,
  bottom: bottom,
);

/// [recordPaneBar] for a [title] that says more than its words: what it shows when they do not fit (a record's
/// number).
PreferredSizeWidget titledRecordPaneBar(
  BuildContext context, {
  required BarTitle title,
  VoidCallback? onClose,
  Key closeKey = const ValueKey('record-pane-close'),
  List<Widget> actions = const [],
  PreferredSizeWidget? bottom,
}) => AppBar(
  title: switch (title.whenCut) {
    _ when title.loading => const SkeletonLine(),
    final short? => CutTitle(
      title.text,
      whenCut: short,
      overflow: TextOverflow.ellipsis,
    ),
    null => Text(title.text, maxLines: 1, overflow: TextOverflow.ellipsis),
  },
  automaticallyImplyLeading: onClose == null,
  actions: [
    ...actions,
    if (onClose case final close?)
      IconButton(
        key: closeKey,
        tooltip: MaterialLocalizations.of(context).closeButtonLabel,
        icon: const Icon(Icons.close),
        onPressed: close,
      ),
  ],
  bottom: bottom,
);
