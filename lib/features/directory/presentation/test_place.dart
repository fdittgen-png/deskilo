// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the page of a published test business says to its visitor.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/kit/test_mark.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../domain/public_workspace.dart';

/// The first words of a test business's page, under its name: the mark, and that nothing there is for real. Nothing at all
/// where the server does not say that it is a test.
class TestPlaceSentence extends StatelessWidget {
  const TestPlaceSentence(this.place, {super.key});

  final PublicWorkspace place;

  @override
  Widget build(BuildContext context) {
    if (!place.isTest) return const SizedBox.shrink();
    return Padding(
      key: const ValueKey('public-workspace-test'),
      padding: const EdgeInsets.only(left: MeSpace.s4, right: MeSpace.s4, bottom: MeSpace.s3),
      child: Row(
        children: [
          const TestMark(),
          const SizedBox(width: MeSpace.s2),
          Expanded(child: Text(context.l10n.portalTestBusiness)),
        ],
      ),
    );
  }
}
