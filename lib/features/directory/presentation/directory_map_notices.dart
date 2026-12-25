// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3684 -- what the map could not do, said in a line, never a silent grey
// area or a missing pin: the background that did not load, the places
// that have no pin and why, and nothing to pin at all.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../providers/directory_location_providers.dart';

/// One line over or above the map, with its Try again when there is
/// something to try again.
class DirectoryMapNotice extends StatelessWidget {
  const DirectoryMapNotice({
    super.key,
    required this.icon,
    required this.lines,
    this.onRetry,
    this.retryKey,
    this.elevated = false,
  });

  final IconData icon;

  /// The sentences, each with its own key so a test reads one of them.
  final List<(ValueKey<String>, String)> lines;
  final VoidCallback? onRetry;
  final ValueKey<String>? retryKey;

  /// Over the map: a raised surface, so it reads on any background.
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final row = Padding(
      padding: const EdgeInsetsDirectional.only(start: AppSpacing.sm),
      child: Row(
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (key, text) in lines)
                    Text(text, key: key, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ),
          if (onRetry case final retry?)
            TextButton(
              key: retryKey,
              onPressed: retry,
              child: Text(context.l10n.commonRetry),
            ),
        ],
      ),
    );
    if (!elevated) return row;
    return Material(
      elevation: 2,
      borderRadius: AppRadius.mdAll,
      color: theme.colorScheme.surface,
      child: row,
    );
  }
}

/// In place of the map when there is no pin to show: a sentence, not an
/// empty continent.
class DirectoryMapPlaceholder extends StatelessWidget {
  const DirectoryMapPlaceholder({
    super.key,
    required this.text,
    this.busy = false,
  });

  final String text;

  /// The places are still being looked up: the hourglass alone, with
  /// [text] as what it says, since a status line above may say it too.
  final bool busy;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    child: Center(
      child: Padding(
        padding: AppSpacing.mdAll,
        child: busy
            ? Icon(Icons.hourglass_top, semanticLabel: text)
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.wrong_location_outlined),
                  const SizedBox(height: AppSpacing.sm),
                  Text(text, textAlign: TextAlign.center),
                ],
              ),
      ),
    ),
  );
}

/// How many cards have no pin and why: no address, or a lookup that failed, with Try again for every failed one. A place
/// still being looked up is not counted yet, nor the selected place: unplaced, it has its own status line. Nothing when all
/// are placed.
class DirectoryPinsMissing extends ConsumerWidget {
  const DirectoryPinsMissing({super.key, required this.unplaced, required this.noAddress, required this.failed});

  final int unplaced;
  final int noAddress;

  /// The addresses whose lookup failed.
  final List<String> failed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (unplaced == 0) return const SizedBox.shrink();
    final l10n = context.l10n;
    return DirectoryMapNotice(
      icon: Icons.location_off_outlined,
      lines: [
        (const ValueKey('directory-pins-missing'), l10n.directoryPinsMissing(unplaced)),
        if (noAddress > 0) (const ValueKey('directory-pins-no-address'), l10n.directoryPinsNoAddress(noAddress)),
        if (failed.isNotEmpty) (const ValueKey('directory-pins-failed'), l10n.directoryPinsLookupFailed(failed.length)),
      ],
      retryKey: const ValueKey('directory-pins-retry'),
      onRetry: failed.isEmpty
          ? null
          : () {
              for (final address in failed) {
                ref.invalidate(directoryAddressLocationProvider(address));
              }
            },
    );
  }
}

/// Back to the selection, or every loaded place in view: the two explicit ways out of a map moved by hand.
class DirectoryMapControls extends StatelessWidget {
  const DirectoryMapControls({super.key, required this.onRecenter, required this.onShowAll});

  /// Null while the map has no place to show.
  final VoidCallback? onRecenter;
  final VoidCallback? onShowAll;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    spacing: AppSpacing.xs,
    children: [
      IconButton.filledTonal(
        key: const ValueKey('directory-map-recenter'),
        tooltip: context.l10n.directoryLocate,
        onPressed: onRecenter,
        icon: const Icon(Icons.center_focus_strong),
      ),
      IconButton.filledTonal(
        key: const ValueKey('directory-map-show-all'),
        tooltip: context.l10n.discoveryShowAllLoaded,
        onPressed: onShowAll,
        icon: const Icon(Icons.zoom_out_map),
      ),
    ],
  );
}
