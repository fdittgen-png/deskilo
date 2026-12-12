// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S6 -- under the header of a conversation with one person, the businesses we both belong to, each a chip in its
// own hue (the same hue it has on every Me surface): where we know each other from, at a glance. None shared shows
// nothing; a failed read says so, with Try again, and never looks like "none".
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../directory/providers/inbox_marks.dart';
import 'kit/me_source_chip.dart';
import 'kit/me_tokens.dart';

class MeSharedBusinesses extends ConsumerWidget {
  const MeSharedBusinesses({super.key, required this.peer});

  /// The other person of the conversation.
  final String peer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final t = MeTokens.of(context);
    final label = Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: t.secondaryText);
    final shared = ref.watch(sharedWorkspacesProvider(peer));
    final Widget? line = switch (shared) {
      AsyncData(:final value) when value.isNotEmpty => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            Text(l10n.meThreadShared, style: label),
            for (final business in value) ...[
              const SizedBox(width: MeSpace.s2),
              MeSourceChip(
                key: ValueKey('me-thread-shared-${business.id}'),
                chipKey: ValueKey('me-thread-shared-chip-${business.id}'),
                label: business.name,
                selected: false,
                hue: t.sourceHueOf(business.id),
              ),
            ],
          ],
        ),
      ),
      // a failed read says so at once, also while it is being tried again
      _ when shared.hasError && !shared.hasValue => Row(
        key: const ValueKey('me-thread-shared-failed'),
        children: [
          Expanded(child: Text(l10n.meThreadSharedFailed, style: label)),
          TextButton(
            key: const ValueKey('me-thread-shared-retry'),
            onPressed: () => ref.invalidate(sharedWorkspacesProvider(peer)),
            child: Text(l10n.commonRetry),
          ),
        ],
      ),
      _ => null,
    };
    if (line == null) return const SizedBox.shrink();
    return Container(
      key: const ValueKey('me-thread-shared'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: MeSpace.s4,
        vertical: MeSpace.s2,
      ),
      decoration: BoxDecoration(
        color: t.canvas,
        border: Border(bottom: BorderSide(color: t.decorativeBorder)),
      ),
      child: line,
    );
  }
}
