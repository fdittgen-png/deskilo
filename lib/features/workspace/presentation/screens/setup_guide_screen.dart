// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup guide on a narrow window: a page of its own with the one list. On a
// wide window the same list stands beside the open step (setup_desk.dart).
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../widgets/setup_guide_list.dart';

/// The page of the setup guide, from creation to the first goal and beyond, called as the menu calls it.
class SetupGuideScreen extends StatelessWidget {
  const SetupGuideScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: pageBar(context, title: context.l10n.configureWorkspaceTitle),
    // Built when it is first drawn: under a step opened by its address the list
    // was never laid out, and an arrow key measures every control there is.
    body: LayoutBuilder(builder: (context, _) => const SetupGuideList()),
  );
}
