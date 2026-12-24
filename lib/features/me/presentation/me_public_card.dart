// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S5 -- the person as others see them, for the viewer they pick: a member of their places, anyone signed in,
// anyone at all (the published card) or only themselves. It is the server's own answer (preview_my_account), re-asked
// after every confirmed save, so the card follows each change of "Who sees me" and never shows a change before the
// personal home kept it. Contact details stay masked where the person asked for it (PrivateValue).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/loading_view.dart';
import '../../../core/ui/me_kit/me_dial.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../core/ui/private_value.dart';
import '../domain/visibility.dart';
import '../providers/me_providers.dart';
import 'visibility_labels.dart';

class MePublicCard extends ConsumerStatefulWidget {
  const MePublicCard({super.key});

  @override
  ConsumerState<MePublicCard> createState() => _MePublicCardState();
}

class _MePublicCardState extends ConsumerState<MePublicCard> {
  PreviewAudience _viewer = PreviewAudience.mySpaces;

  static const _viewers = [
    PreviewAudience.mySpaces,
    PreviewAudience.signedIn,
    PreviewAudience.public,
    PreviewAudience.nobody,
  ];

  static IconData _viewerIcon(PreviewAudience viewer) => switch (viewer) {
    PreviewAudience.mySpaces => Icons.diversity_3_outlined,
    PreviewAudience.signedIn => Icons.person_search_outlined,
    PreviewAudience.public => Icons.public,
    PreviewAudience.nobody => Icons.lock_outline,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = MeTokens.of(context);
    final text = Theme.of(context).textTheme;
    final view = ref.watch(visibilityPreviewProvider(_viewer));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.visibilityPreviewTitle,
          style: text.titleMedium?.meDisplay.copyWith(color: t.text),
        ),
        // #2558 -- what is saved, never a change still being made.
        Text(
          l10n.visibilitySavedPreview,
          key: const ValueKey('visibility-preview-saved'),
          style: text.labelMedium?.copyWith(color: t.secondaryText),
        ),
        Text(
          l10n.visibilitySavedPreviewHint,
          style: text.bodySmall?.copyWith(color: t.secondaryText),
        ),
        const SizedBox(height: MeSpace.s3),
        MeDial<PreviewAudience>(
          key: const ValueKey('me-public-card-viewer'),
          id: 'me-public-card-viewer',
          options: [
            for (final viewer in _viewers)
              MeDialOption(
                viewer,
                previewAudienceLabel(l10n, viewer),
                _viewerIcon(viewer),
              ),
          ],
          selected: _viewer,
          onSelected: (viewer) => setState(() => _viewer = viewer),
        ),
        const SizedBox(height: MeSpace.s4),
        AnimatedSwitcher(
          duration: MeMotion.standardOf(context),
          switchInCurve: MeMotion.standardCurve,
          child: switch (view) {
            AsyncData(:final value) => _Card(
              key: ValueKey(_viewer),
              view: value,
            ),
            AsyncError(:final error) => ReadFailureBanner(
              error: error,
              onRetry: () => ref.invalidate(visibilityPreviewProvider(_viewer)),
            ),
            _ => const LoadingView(),
          },
        ),
      ],
    );
  }
}

/// The card itself: who they are first, then how to reach them, then whether they can write.
class _Card extends StatelessWidget {
  const _Card({super.key, required this.view});

  final AccountView view;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = MeTokens.of(context);
    final text = Theme.of(context).textTheme;
    final name = view.name;
    Widget line(String key, IconData icon, Widget child) => Padding(
      key: ValueKey(key),
      padding: const EdgeInsets.only(top: MeSpace.s3),
      child: Row(
        children: [
          Icon(icon, size: MeSpace.s5, color: t.secondaryText),
          const SizedBox(width: MeSpace.s3),
          Expanded(child: child),
        ],
      ),
    );
    Widget contact(String key, IconData icon, String value) => line(
      key,
      icon,
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: PrivateValue(
          onlyWhereOffered: true,
          revealKey: ValueKey('$key-reveal'),
          child: Text(value),
        ),
      ),
    );
    return Container(
      key: const ValueKey('visibility-preview'),
      padding: const EdgeInsets.all(MeSpace.s5),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: MeRadius.panelAll,
        border: Border.all(color: t.decorativeBorder),
        boxShadow: MeElevation.e2(t),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _Avatar(
                initial: name == null || name.isEmpty
                    ? null
                    : name.characters.first.toUpperCase(),
              ),
              const SizedBox(width: MeSpace.s4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (name != null)
                      Text(
                        name,
                        key: const ValueKey('visibility-preview-name'),
                        style: text.titleLarge?.meDisplay.copyWith(
                          color: t.text,
                        ),
                      )
                    else if (view.isEmpty)
                      Text(
                        l10n.visibilityPreviewNothing,
                        key: const ValueKey('visibility-preview-nothing'),
                        style: text.titleSmall?.copyWith(
                          color: t.secondaryText,
                        ),
                      ),
                    if (view.profession case final profession?)
                      Text(
                        profession,
                        key: const ValueKey('visibility-preview-profession'),
                        style: text.bodyMedium?.copyWith(
                          color: t.secondaryText,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (view.bio case final bio?)
            Padding(
              key: const ValueKey('visibility-preview-bio'),
              padding: const EdgeInsets.only(top: MeSpace.s4),
              child: Text(bio, style: text.bodyMedium?.copyWith(color: t.text)),
            ),
          if (view.whatsapp case final whatsapp?)
            contact(
              'visibility-preview-whatsapp',
              Icons.chat_outlined,
              whatsapp,
            ),
          if (view.email case final email?)
            contact('visibility-preview-email', Icons.alternate_email, email),
          if (view.presenceShared)
            line(
              'visibility-preview-presence',
              Icons.location_on_outlined,
              Text(
                view.presence ?? l10n.visibilityPresence,
                style: text.bodyMedium?.copyWith(color: t.text),
              ),
            ),
          line(
            'visibility-preview-reach',
            view.canMessage
                ? Icons.forum_outlined
                : Icons.speaker_notes_off_outlined,
            Text(
              view.canMessage
                  ? l10n.visibilityPreviewCanWrite
                  : l10n.visibilityPreviewCannotWrite,
              style: text.bodyMedium?.copyWith(color: t.text),
            ),
          ),
        ],
      ),
    );
  }
}

/// The person's initial on the accent gradient, the one place Me's gradient rings the person; a lock when the
/// viewer does not see the name.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.initial});

  final String? initial;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    final shown = initial;
    return Container(
      width: MeSpace.s14,
      height: MeSpace.s14,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: shown == null ? null : t.gradient,
        color: shown == null ? t.subtle : null,
      ),
      child: shown == null
          ? Icon(Icons.lock_outline, color: t.secondaryText)
          : Text(
              shown,
              style: Theme.of(context).textTheme.titleLarge?.meDisplay
                  .copyWith(color: t.onAccent),
            ),
    );
  }
}
