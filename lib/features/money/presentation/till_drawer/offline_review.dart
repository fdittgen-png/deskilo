// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4373 (CS11) -- the sales of a till session that came in offline and need a look, as the person who runs the drawer
// sees them: each sale the server refused, with its reason (its cash stays in the count), and the sale numbers the
// server never received (made on a device, never sent: not signed). Nothing when everything came in, or where the
// offline till is not wired. #4628: a read that failed is said with Try again, never shown as nothing.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../workspace/providers/workspace_clock_providers.dart' show businessHadDateProvider;
import '../../domain/till_offline.dart' show OfflineList;
import '../../providers/till_providers.dart';
import '../till_text.dart';

/// The sales of [sessionId] recorded offline that the server refused or never received.
class TillOfflineReview extends ConsumerWidget {
  const TillOfflineReview({
    super.key,
    required this.workspaceId,
    required this.sessionId,
  });

  final String workspaceId;
  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final read = tillOfflineReviewProvider((workspaceId: workspaceId, sessionId: sessionId));
    final value = ref.watch(read);
    // the offline till is not wired here: it has nothing to say
    if (value.error is UnimplementedError) return const SizedBox.shrink();
    return AsyncReadBody.part(
      value: value,
      retryKey: ValueKey('drawer-offline-retry-$sessionId'),
      onRetry: () => ref.invalidate(read),
      data: (list) => _review(context, list, dated: ref.watch(businessHadDateProvider)),
    );
  }

  /// The sales the server refused, each with its reason, and the numbers missing; [dated]: the business had a chosen date.
  Widget _review(BuildContext context, OfflineList list, {required bool dated}) {
    if (list.refused.isEmpty && list.gaps.isEmpty) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        key: ValueKey('drawer-offline-$sessionId'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.tillOfflineReviewTitle,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          for (final r in list.refused)
            Text(
              l10n.tillOfflineReportRefused(
                r.seq,
                tillOfflineReasonText(l10n, r.refusal, dated: dated),
              ),
              key: ValueKey('drawer-offline-refused-${r.seq}'),
            ),
          if (list.gaps.isNotEmpty)
            Text(
              l10n.tillOfflineGaps(list.gaps.join(', ')),
              key: const ValueKey('drawer-offline-gaps'),
            ),
        ],
      ),
    );
  }
}
