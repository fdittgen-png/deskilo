// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2563 C1 — Me › Home: the workspaces my personal account names that this
// server does not list as one of my spaces — a workspace on another
// installation, or a saved one I hold no membership with here. Read from
// my personal home alone (`my_personal_workspace_refs_v1`), so it works
// with no workspace selected and on a home that hosts none. A workspace on
// another installation says plainly that its membership is not verified
// yet, or no longer confirmed (stale): nothing here claims more than the
// home knows, and nothing here grants anything.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/member.dart';
import '../../workspace/presentation/member_labels.dart';
import '../domain/personal_workspace_refs.dart';
import '../providers/me_providers.dart';

class PersonalRefsSection extends ConsumerWidget {
  const PersonalRefsSection({super.key});

  static String detail(AppLocalizations l10n, PersonalWorkspaceRef ref) =>
      [standing(l10n, ref), if (ref.isDefault) l10n.meRefDefault].join(' · ');

  /// The person's standing at the business of [ref], or why it is not known.
  static String standing(AppLocalizations l10n, PersonalWorkspaceRef ref) => switch (ref.status) {
    _ when ref.freshness == RefFreshness.unavailable => l10n.meRefUnverified,
    _ when ref.freshness == RefFreshness.stale => l10n.meRefStale,
    _ when ref.statusUnknown => l10n.meRefStatusUnknown,
    null => l10n.meRefNoRelationship,
    final status => memberStatusLabel(l10n, MemberStatus.values.byName(status.name)),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final answer = ref.watch(personalWorkspaceRefsProvider);
    if (answer.hasError) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: ReadFailureBanner(
          key: const ValueKey('me-refs-unavailable'),
          error: answer.error!,
          onRetry: () => ref.invalidate(personalWorkspaceRefsProvider),
        ),
      );
    }
    final refs = refsOfCurrentAccount(answer)?.beyondLocalSpaces ?? const [];
    if (refs.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('me-refs'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            left: AppSpacing.xs,
            top: AppSpacing.lg,
            bottom: AppSpacing.xs,
          ),
          child: Text(
            l10n.meRefsTitle,
            style: Theme.of(context).textTheme.titleMedium?.strong,
          ),
        ),
        for (final item in refs)
          ListTile(
            key: ValueKey('me-ref-${item.networkId}'),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
            ),
            leading: Icon(
              item.freshness == RefFreshness.unavailable ||
                      item.freshness == RefFreshness.stale
                  ? Icons.cloud_off_outlined
                  : Icons.meeting_room_outlined,
            ),
            title: Text(
              item.label ?? l10n.meRefUnnamed,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(detail(l10n, item)),
            trailing: item.isFavorite
                ? Icon(
                    Icons.star,
                    color: scheme.primary,
                    semanticLabel: l10n.meGroupFavorites,
                  )
                : null,
          ),
      ],
    );
  }
}
