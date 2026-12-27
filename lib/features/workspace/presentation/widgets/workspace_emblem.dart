// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1289 — the space's own mark, shown beneath the product's.
//
// Where it appears is a product decision, written down here and in the
// guides rather than sprinkled: the drawer header, always; everywhere else
// the business stands in its icon (workspace_avatar.dart). Not the app bar of every screen —
// that is where this kind of feature goes to die — and not the boot
// splash, whose own comment says boot must not wait on a logo.
// #2313 adds one place: the curtain that plays while a person opens the
// space from Me (space_entry.dart), and only with the logo already
// loaded — the entry never waits for it.
//
// Absent, still loading, too slow, undecodable: the app renders exactly
// as it did before emblems existed. That is the first test, not an
// afterthought.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/business_icon.dart';
import '../../../../core/ui/kit/kit_metrics.dart';
import '../../providers/workspace_providers.dart';

/// The picture of the business that is open, with the corners of its icon; nothing while it has none.
class WorkspaceEmblem extends ConsumerWidget {
  const WorkspaceEmblem({super.key, this.height = 28});

  /// The drawn height; the width follows the image's aspect.
  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = ref.watch(workspaceEmblemProvider).value;
    if (bytes == null || bytes.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: KitMetrics.chipInset),
      child: ClipRRect(
        borderRadius: BusinessIcon.cornersOf(height),
        child: Image.memory(
          bytes,
          height: height,
          fit: BoxFit.contain,
          alignment: Alignment.centerLeft,
          // A stored image that will not decode is not an error a member
          // can act on: the space simply shows no emblem.
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
          semanticLabel: '',
        ),
      ),
    );
  }
}
