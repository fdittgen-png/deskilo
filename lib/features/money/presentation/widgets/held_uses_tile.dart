// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- on a member's page: what they hold of the business's catalogue, the uses left in each unit (the half days of
// their carnets and packages, the sessions of their passes) and the memberships in force.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../providers/use_catalogue_providers.dart';
import '../screens/use_catalogue_screen.dart' show priceUnitCountText;

class HeldUsesTile extends ConsumerWidget {
  const HeldUsesTile({
    super.key,
    required this.workspaceId,
    required this.memberId,
  });

  final String workspaceId;
  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final key = (workspaceId: workspaceId, memberId: memberId);
    return AsyncReadBody<HeldUses>.part(
      value: ref.watch(heldUsesProvider(key)),
      onRetry: () => ref.invalidate(heldUsesProvider(key)),
      data: (held) => ListTile(
        key: const ValueKey('held-uses'),
        leading: const Icon(Icons.style_outlined),
        title: Text(l10n.heldUsesTitle),
        subtitle: Text(
          held.isEmpty
              ? l10n.heldUsesNone
              : [
                  for (final m in held.memberships)
                    l10n.heldUsesMembership(m.sharePct == null ? m.name : format.ratePercent(m.sharePct!)),
                  for (final MapEntry(key: unit, value: n) in held.left.entries)
                    if (n > 0)
                      l10n.heldUsesLeft(priceUnitCountText(l10n, unit, n)),
                ].join(' · '),
        ),
      ),
    );
  }
}
