// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me › Home — what a person does with a row of their own list: star it, give
// it stars, move it up or down. Kept on this device (SpacePrefs). The heart
// and the stars given stay visible beside the name; the choices sit in one
// menu so the row keeps its height.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import 'kit/me_tokens.dart';

/// One way out of a space: the menu lists one per side of the row.
class SpaceLeaveItem {
  const SpaceLeaveItem({
    required this.id,
    required this.label,
    required this.onLeave,
    this.enabled = true,
  });
  final String id, label;
  final VoidCallback onLeave;
  final bool enabled;
}

/// What the row menu can ask for: one type per entry, so the handler
/// below reads its choice instead of parsing it.
sealed class _MenuAction {
  const _MenuAction();
}

class _Favorite extends _MenuAction {
  const _Favorite();
}

class _MoveToGroup extends _MenuAction {
  const _MoveToGroup();
}

class _Up extends _MenuAction {
  const _Up();
}

class _Down extends _MenuAction {
  const _Down();
}

/// [stars] 1–5, or null to clear the rating.
class _Rate extends _MenuAction {
  const _Rate(this.stars);
  final int? stars;
}

class _Leave extends _MenuAction {
  const _Leave(this.item);
  final SpaceLeaveItem item;
}

class SpaceRowControls extends StatelessWidget {
  const SpaceRowControls({
    super.key,
    required this.rowKey,
    required this.name,
    required this.favorite,
    required this.rating,
    required this.onFavorite,
    required this.onRate,
    this.onUp,
    this.onDown,
    this.leave = const [],
    this.onMoveToGroup,
    this.hostedOn,
  });

  /// #2343 — the server the space lives on, said first in the menu.
  final String? hostedOn;

  final String rowKey, name;
  final bool favorite;
  final int? rating;
  final VoidCallback onFavorite;
  final ValueChanged<int?> onRate;

  /// Null when the row cannot move that way.
  final VoidCallback? onUp, onDown;

  /// The ways to leave, one per side; owners cannot (they hand over first).
  final List<SpaceLeaveItem> leave;

  /// Opens the choice of group; null hides the entry.
  final VoidCallback? onMoveToGroup;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final key = 'space-menu-$rowKey';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (favorite)
          Icon(
            Icons.favorite,
            key: ValueKey('space-favorite-$rowKey'),
            size: 16,
            color: scheme.error,
          ),
        if (rating != null) ...[
          const SizedBox(width: 6),
          const Icon(Icons.star_rounded, size: 18, color: MeTokens.star),
          const SizedBox(width: 2),
          Text(
            '$rating',
            key: ValueKey('space-rating-$rowKey'),
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ],
        PopupMenuButton<_MenuAction>(
          style: IconButton.styleFrom(
            foregroundColor: scheme.onSurfaceVariant,
            backgroundColor: MeTokens.none,
            side: BorderSide.none,
          ),
          key: ValueKey(key),
          tooltip: l10n.spaceOptions(name),
          onSelected: (action) {
            switch (action) {
              case _Favorite():
                onFavorite();
              case _MoveToGroup():
                onMoveToGroup?.call();
              case _Up():
                onUp?.call();
              case _Down():
                onDown?.call();
              case _Rate(:final stars):
                onRate(stars);
              case _Leave(:final item):
                item.onLeave();
            }
          },
          itemBuilder: (_) => [
            if (hostedOn case final server?) ...[
              PopupMenuItem(
                key: ValueKey('$key-host'),
                enabled: false,
                child: Row(
                  children: [
                    const Icon(Icons.dns_outlined, size: 18),
                    const SizedBox(width: AppSpacing.sm),
                    Flexible(
                      child: Text(
                        context.l10n.spaceHostedOn(server),
                      ),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
            ],
            PopupMenuItem(
              key: ValueKey('$key-favorite'),
              value: const _Favorite(),
              child: Text(
                favorite
                    ? (l10n.spaceFavoriteRemove)
                    : (l10n.spaceFavoriteAdd),
              ),
            ),
            if (onMoveToGroup != null)
              PopupMenuItem(
                key: ValueKey('$key-group'),
                value: const _MoveToGroup(),
                child: Text(l10n.meGroupMove),
              ),
            PopupMenuItem(
              key: ValueKey('$key-up'),
              value: const _Up(),
              enabled: onUp != null,
              child: Text(l10n.spaceMoveUp),
            ),
            PopupMenuItem(
              key: ValueKey('$key-down'),
              value: const _Down(),
              enabled: onDown != null,
              child: Text(l10n.spaceMoveDown),
            ),
            const PopupMenuDivider(),
            for (var n = 5; n >= 1; n--)
              PopupMenuItem(
                key: ValueKey('$key-rate-$n'),
                value: _Rate(n),
                child: SpaceStars(n),
              ),
            PopupMenuItem(
              key: ValueKey('$key-clear'),
              value: const _Rate(null),
              child: Text(l10n.spaceRatingClear),
            ),
            if (leave.isNotEmpty) const PopupMenuDivider(),
            // An owner cannot leave either side: say it once, not per side.
            for (final l in leave.every((l) => !l.enabled)
                ? leave.take(1)
                : leave)
              PopupMenuItem(
                key: ValueKey('$key-leave-${l.id}'),
                value: _Leave(l),
                enabled: l.enabled,
                child: Text(l.label),
              ),
          ],
        ),
      ],
    );
  }
}

/// n of 5 stars, the earned ones gold and filled, the rest plain outlines,
/// with the number beside them — so 3 and 4 cannot be mistaken in a menu.
class SpaceStars extends StatelessWidget {
  const SpaceStars(this.n, {super.key});
  final int n;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: '$n / 5',
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 1; i <= 5; i++)
            Icon(
              i <= n ? Icons.star_rounded : Icons.star_outline_rounded,
              size: 22,
              color: i <= n
                  ? MeTokens.starLit
                  : scheme.onSurfaceVariant.withValues(alpha: .45),
            ),
          const SizedBox(width: 10),
          Text('$n', style: Theme.of(context).textTheme.labelLarge),
        ],
      ),
    );
  }
}
