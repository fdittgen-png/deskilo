// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1823 — who sees what of me, who can write to me, and a live "how
// others see me". It replaces the single per-server switch that used to
// sit at the top of the account messenger.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_settings.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/loading_view.dart';
import '../domain/audience_space.dart';
import '../domain/visibility.dart';
import '../providers/audience_spaces_provider.dart';
import '../providers/me_providers.dart';
import 'public_profile_tile.dart';
import 'visibility_editing.dart';
import 'visibility_flow.dart';
import 'visibility_labels.dart';
import 'visibility_preview.dart';

class VisibilityCard extends ConsumerWidget {
  const VisibilityCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // #2558 — what the personal home saved, or why it cannot be shown: a
    // failed read never falls back to the defaults as if they were saved,
    // and nothing is edited from a value that could not be read.
    final read = ref.watch(myVisibilityProvider);
    // The home's own address names it: the account, not a selected space.
    final home = ref.watch(activeBackendProvider).value?.url;
    // The spaces' names, for the widening question; kept while the card is.
    // #4414 kept: the names wait for a read that answered
    final listed = read.hasValue && !read.hasError
        ? ref.watch(audienceSpacesProvider).value ?? const <AudienceSpace>[]
        : const <AudienceSpace>[];
    String spaceName(String id) => audienceSpaceLabel(
        l10n, listed.where((space) => space.id == id).firstOrNull);

    Widget row(MyVisibility visibility, VisibilityField field,
        {String? question}) {
      final choice = visibility.of(field);
      return ListTile(
        key: ValueKey('visibility-field-${field.wire}'),
        leading: Icon(visibilityFieldIcon(field)),
        title: Text(question ?? visibilityFieldLabel(l10n, field)),
        subtitle: Text(audienceSummary(l10n, choice)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => chooseAudience(
          context,
          field: field,
          current: choice,
          pick: (start) => showAppSheet<FieldAudience>(
            context: context,
            isScrollControlled: true,
            constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.85),
            builder: (_) => AudienceSheet(field: field, current: start),
          ),
          save: (picked, expected) =>
              saveAudience(context, ref, field, visibility.withField(field, expected), picked),
          spaceName: spaceName,
        ),
      );
    }

    Widget question(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.md, AppSpacing.sm, AppSpacing.md, 0),
          child: Text(text, style: Theme.of(context).textTheme.labelLarge),
        );

    final editor = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text(l10n.visibilityTitle,
                style: Theme.of(context).textTheme.titleMedium),
            subtitle: Text(l10n.visibilityIntro),
          ),
          if (home != null && home.isNotEmpty)
            VisibilityHomeTile(home: home),
          if (read.hasError)
            ReadFailureBanner(
              key: const ValueKey('visibility-unavailable'),
              error: read.error!,
              onRetry: () => ref.invalidate(myVisibilityProvider),
            )
          else if (read.value case final visibility?) ...[
            // The three answers most people look for, saved values first.
            row(visibility, VisibilityField.contactChannels,
                question: l10n.visibilityAskContact),
            row(visibility, VisibilityField.reachability,
                question: l10n.visibilityAskWrite),
          ] else
            const LoadingView(),
          // #2211 — the one switch that shows anything to people who are
          // not signed in.
          question(l10n.visibilityAskPublic),
          const PublicProfileTile(),
          // #4414 kept: the editor only over an answered read
          if (read.value case final visibility? when !read.hasError)
            ExpansionTile(
              key: const ValueKey('visibility-more'),
              title: Text(l10n.visibilityMoreSharing),
              children: [
                ListTile(
                  key: const ValueKey('visibility-about-edit'),
                  leading: const Icon(Icons.edit_note_outlined),
                  title: Text(l10n.visibilityAboutMe),
                  subtitle: Text(
                    visibility.profession.isEmpty && visibility.bio.isEmpty
                        ? (l10n.visibilityAboutEmpty)
                        : [visibility.profession, visibility.bio]
                            .where((t) => t.isNotEmpty)
                            .join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => editAboutMe(context, ref, visibility),
                ),
                for (final field in VisibilityField.seen)
                  if (field != VisibilityField.contactChannels)
                    row(visibility, field),
              ],
            ),
        ],
      );
    // #4414 kept: the preview only over an answered read
    final previewed = read.hasValue && !read.hasError;
    return Card(
      key: const ValueKey('me-visibility-card'),
      margin: AppSpacing.gutterAll,
      // #2558 — wide: the editor and the saved preview side by side, 60:40;
      // otherwise the preview follows the editor.
      child: LayoutBuilder(
        builder: (context, box) => previewed &&
                WindowClass.ofWidth(box.maxWidth).atLeast(WindowClass.expanded)
            ? Row(
                key: const ValueKey('visibility-wide'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 6, child: editor),
                  const Expanded(flex: 4, child: VisibilityPreview()),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  editor,
                  if (previewed) ...[
                    const Divider(),
                    const VisibilityPreview(),
                  ],
                ],
              ),
      ),
    );
  }
}
