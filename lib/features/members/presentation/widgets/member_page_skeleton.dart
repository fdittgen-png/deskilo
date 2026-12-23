// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands on a member's page while the member is read: the shape of the
// header card, never an empty name or the initials of nobody.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/skeleton.dart';
import '../../../workspace/providers/workspace_providers.dart';
import 'member_header_cards.dart';

/// The name the page of [memberId] shows, or null while it is still read:
/// right after a new profile was saved, the names read before do not have it.
/// Somebody whose name is missing or could not be read is called a member.
String? shownMemberName(BuildContext context, WidgetRef ref, String memberId) {
  final names = ref.watch(memberNamesProvider);
  final name = (names.settled?[memberId] ?? '').trim();
  if (name.isNotEmpty) return name;
  return names.isLoading ? null : context.l10n.memberRoleMember;
}

/// The header card of a member still read: a circle for the picture, a line
/// for the name and one for what stands under it.
class MemberPageSkeleton extends StatelessWidget {
  const MemberPageSkeleton({super.key});

  /// Narrower than the name's line, as the texts under a name are.
  static const double _detailWidth = 96;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      key: const ValueKey('member-page-skeleton'),
      label: context.l10n.memberPageLoading,
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: AppSpacing.lgAll,
        child: Card(
          child: Padding(
            padding: AppSpacing.lgAll,
            child: Row(
              children: [
                const SkeletonBlock(
                  width: MemberHeaderCard.avatarRadius * 2,
                  height: MemberHeaderCard.avatarRadius * 2,
                  round: true,
                ),
                const SizedBox(width: AppSpacing.lg),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpacing.sm,
                  children: [
                    SkeletonLine(style: text.titleLarge),
                    SkeletonLine(width: _detailWidth, style: text.bodySmall),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
