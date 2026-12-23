// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1514 — the strip that makes filming mode impossible to forget.
//
// The requirement is not "there is a switch somewhere". It is that
// nobody records for ten minutes believing the mode was on, and — the
// other way round, which is the dangerous one — that nobody works for a
// day on invented names believing they are real. So this is a permanent
// strip above the navigator, not a snackbar, not a badge on one screen
// and not a colour somebody has to notice.
//
// It renders INSIDE the MaterialApp's builder, next to the Demo bar
// (#1379), for the same reason that one does: above the navigator there
// is neither a theme nor a translation. Off, it returns its child
// untouched and costs one boolean read.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../l10n/context_l10n.dart';
import '../theme/app_spacing.dart';
import '../ui/app_snack.dart';
import 'recording_providers.dart';

/// #1514 — the other half of the seam: a form that is SHOWING an
/// invented person must not be allowed to save it.
///
/// Substituting on the way out would otherwise substitute on the way
/// back in: an identity form prefilled from the seam and saved would
/// write the pseudonym over somebody's real details, and the record
/// would be gone. The three identity forms call this first; it says so
/// and refuses, rather than saving something that looks like a success.
///
/// Returns true when the caller must stop.
bool refusedWhileRecording(BuildContext context, WidgetRef ref) =>
    _refused(context, ref, (l10n) => l10n.recordingPrivacyWriteRefused);

/// The same for a document opened on the screen: it carries the true people, so it is not shown while the app is being
/// filmed; it can still be downloaded and shared. Returns true when the caller must stop.
bool documentRefusedWhileRecording(BuildContext context, WidgetRef ref) =>
    _refused(context, ref, (l10n) => l10n.recordingPrivacyDocumentRefused);

/// Says [why] and answers true while the app is being filmed.
bool _refused(BuildContext context, WidgetRef ref, String Function(AppLocalizations l10n) why) {
  if (!ref.read(recordingPrivacyProvider)) return false;
  AppSnack.error(context, why(context.l10n));
  return true;
}

/// Wraps [child] with the filming-mode strip while the mode is on.
class RecordingBanner extends ConsumerWidget {
  const RecordingBanner({required this.child, super.key});

  static const Key bannerKey = Key('recording-privacy-banner');

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(recordingPrivacyProvider)) return child;
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final label = l10n.recordingPrivacyBadge;
    final hint = l10n.recordingPrivacyBadgeHint;
    return Column(
      children: [
        Material(
          // The tertiary container, not the demo bar's secondary one: the
          // two can never be on together (Demo has no live data to
          // protect), but they must not be mistaken for one another in a
          // screenshot either.
          color: scheme.tertiaryContainer,
          child: SafeArea(
            key: bannerKey,
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              child: Semantics(
                label: hint,
                child: Row(
                  children: [
                    Icon(
                      Icons.videocam_outlined,
                      size: 18,
                      color: scheme.onTertiaryContainer,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        label,
                        style: Theme.of(context)
                            .textTheme
                            .labelLarge
                            ?.copyWith(color: scheme.onTertiaryContainer),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}
