// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is said of a published test business: to the visitor on its page, and to whoever is about to publish it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/kit/test_mark.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../domain/public_workspace.dart';
import '../providers/test_side_providers.dart';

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

/// The line before the switch that publishes the page of [workspaceId], where that is a test business: publishing it is
/// allowed, and everybody will see it. Nothing for a real one.
class PublishTestLine extends ConsumerWidget {
  const PublishTestLine(this.workspaceId, {super.key});

  final String? workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(testSideIdsProvider).contains(workspaceId)) return const SizedBox.shrink();
    return Padding(
      key: const ValueKey('publish-test-line'),
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Text(context.l10n.portalTestPublish),
    );
  }
}
