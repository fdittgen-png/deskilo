// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S7 -- Me › Discover: the directory's map and list, side by side where they fit, with a place opened in Me's
// peek rather than on a page of its own. The place's page is the directory's (PublicWorkspaceView, in the personal
// theme), so Ask to join and Write to the hosts are the same actions wherever a place is opened.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../directory/presentation/directory_screen.dart';
import '../../directory/presentation/public_workspace_view.dart';
import 'kit/me_peek.dart';

class MeDiscover extends StatelessWidget {
  const MeDiscover({super.key, this.focusSearch = false, this.initialKind});

  /// DirectoryScreen.focusSearch.
  final bool focusSearch;

  /// DirectoryScreen.initialKind.
  final String? initialKind;

  @override
  Widget build(BuildContext context) => DirectoryScreen(
    embedded: true,
    focusSearch: focusSearch,
    initialKind: initialKind,
    onOpenPlace: (context, place) => unawaited(
      MePeek.show<void>(
        context,
        builder: (_) => PublicWorkspaceView(workspace: place, personal: true),
      ),
    ),
  );
}
