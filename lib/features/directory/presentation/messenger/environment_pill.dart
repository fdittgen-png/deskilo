// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/test_mark.dart';
import '../../providers/test_side_providers.dart';

/// A workspace's name, followed by the mark of a test business when it is one. Two spaces of one pair carry the same
/// name, so the mark is what tells them apart; a real one stands without any.
class EnvironmentLabel extends StatelessWidget {
  const EnvironmentLabel(this.name, {required this.isProd, super.key});
  final String name;
  final bool isProd;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Flexible(child: Text(name, overflow: TextOverflow.ellipsis)),
      if (!isProd) ...const [
        SizedBox(width: AppSpacing.sm),
        TestMark(key: ValueKey('env-pill-dev')),
      ],
    ],
  );
}

/// Where a conversation takes place, on one line; with the mark when that is the test side of a business of mine.
class ConversationPlace extends ConsumerWidget {
  const ConversationPlace(this.place, {required this.workspaceId, this.style, super.key});

  /// The words: the business, and what the conversation is about.
  final String place;

  /// The business the conversation belongs to; null for one between two people, or on another server.
  final String? workspaceId;
  final TextStyle? style;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref.watch(testSideIdsProvider).contains(workspaceId)
      ? DefaultTextStyle.merge(style: style, child: EnvironmentLabel(place, isProd: false))
      : Text(place, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
}
