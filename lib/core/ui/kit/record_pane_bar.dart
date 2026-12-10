// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 1 -- the header of a record pane: the record shown beside a list on the desk (a member, a booking, an
// order), or alone on a phone. One header for every pane, beside `ListDetailScaffold`, never an `AppBar` built per
// pane: the record's name on one line, its own actions, and the close of the pane where it has one -- never a back
// arrow beside a close.
import 'package:flutter/material.dart';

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
}) => AppBar(
  title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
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
