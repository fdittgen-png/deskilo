// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S5 -- Me › Who sees me: each part of the profile with its own dial of audiences, and the public card that
// follows every saved change, for the viewer the person picks. Wide, the page has the card beside the parts; narrow, it
// follows them. A change goes through the one checked save of every "who sees me" editor (chooseAudience): widening
// asks first, a conflict shows the saved value beside the change, a home without the checked writer says so.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_settings.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/loading_view.dart';
import '../../../core/ui/me_kit/me_card.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../domain/visibility.dart';
import '../providers/me_providers.dart';
import 'me_audience_dial.dart';
import 'me_public_card.dart';
import 'public_profile_tile.dart';
import 'visibility_editing.dart';
import 'visibility_flow.dart';
import 'whatsapp_shares_tile.dart';

class MeWhoSeesMe extends ConsumerWidget {
  const MeWhoSeesMe({super.key, this.card = true, this.toKnown});

  /// Whether the person as others see them follows the parts; where there is room for it the page shows them beside.
  final bool card;

  /// To the list of the businesses that know the person, which stands on the page of this one.
  final VoidCallback? toKnown;

  /// The parts in the order a person thinks of them: who I am, what I do, how to reach me, where I am, who may
  /// write to me, and what a business I work for learns.
  static const _parts = [
    VisibilityField.identity,
    VisibilityField.about,
    VisibilityField.contactChannels,
    VisibilityField.presence,
    VisibilityField.reachability,
    VisibilityField.busyTimes,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final t = MeTokens.of(context);
    final text = Theme.of(context).textTheme;
    // #2558 -- what the personal home saved, or why it cannot be shown: never the defaults dressed as saved.
    final read = ref.watch(myVisibilityProvider);
    final home = ref.watch(activeBackendProvider).value?.url;
    // #4414 kept: whether the read answered steers the layout; the failure itself is shown below
    final answered = read.hasValue && !read.hasError;
    final editing = VisibilityEditing(ref);
    final spaceName = editing.spaceNamer(context, answered: answered);

    return Column(
      key: const ValueKey('me-who-sees-me'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: MeSpace.s4, right: MeSpace.s4, bottom: MeSpace.s2),
          child: Text(l10n.visibilityIntro, style: text.bodySmall?.copyWith(color: t.secondaryText)),
        ),
        if (read.hasError)
          ReadFailureBanner(
            key: const ValueKey('visibility-unavailable'),
            error: read.error!,
            onRetry: () => ref.invalidate(myVisibilityProvider),
          )
        else if (read.value case final visibility?)
          for (final field in _parts)
            MeAudienceDial(
              field: field,
              visibility: visibility,
              question: switch (field) {
                VisibilityField.contactChannels => l10n.visibilityAskContact,
                VisibilityField.reachability => l10n.visibilityAskWrite,
                _ => null,
              },
              note: switch (field) {
                VisibilityField.identity => l10n.meAudienceAlways,
                VisibilityField.busyTimes => l10n.visibilityBusyTimesNote,
                // a membership shows what a business needs, whatever is chosen here
                VisibilityField.contactChannels when _toNobody(visibility) => l10n.visibilityContactMembership,
                _ => null,
              },
              way: switch (toKnown) {
                final go? when field == VisibilityField.contactChannels && _toNobody(visibility) => (
                  label: l10n.visibilityContactWho,
                  key: const ValueKey('visibility-contact-known'),
                  go: go,
                ),
                _ => null,
              },
              onEditAbout: field == VisibilityField.about ? () => editing.editAbout(context, visibility) : null,
              onPick: (audience) => _change(context, ref, visibility, field, audience, spaceName),
            )
        else
          const LoadingView(),
        const WhatsappSharesTile(),
        // #2211 -- the one switch that shows anything to people who are not signed in.
        const PublicProfileTile(),
        if (home != null && home.isNotEmpty) VisibilityHomeTile(home: home),
        if (card && answered)
          const Padding(
            padding: EdgeInsets.all(MeSpace.s4),
            child: MeCard(child: MePublicCard()),
          ),
      ],
    );
  }

  /// Whether the person shows their contact details to nobody.
  static bool _toNobody(MyVisibility visibility) =>
      visibility.of(VisibilityField.contactChannels).audience == VisibilityAudience.nobody;

  /// A pill of [field]'s dial was tapped. Any audience but chosen places is the change itself; chosen places opens
  /// the sheet to pick them. A change reviewed after a conflict reopens the sheet from the person's draft.
  Future<void> _change(
    BuildContext context,
    WidgetRef ref,
    MyVisibility visibility,
    VisibilityField field,
    VisibilityAudience tapped,
    String Function(String id) spaceName,
  ) {
    final current = visibility.of(field);
    var first = true;
    Future<FieldAudience?> sheet(FieldAudience start) =>
        showAppSheet<FieldAudience>(
          context: context,
          isScrollControlled: true,
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.85,
          ),
          builder: (_) => AudienceSheet(field: field, current: start),
        );
    return chooseAudience(
      context,
      field: field,
      current: current,
      pick: (start) async {
        if (!first) return sheet(start);
        first = false;
        if (tapped != VisibilityAudience.chosenSpaces) {
          return FieldAudience(tapped);
        }
        return sheet(
          FieldAudience(VisibilityAudience.chosenSpaces, current.workspaces),
        );
      },
      save: (picked, expected) => VisibilityEditing(ref)
          .save(context, field, visibility.withField(field, expected), picked),
      spaceName: spaceName,
    );
  }
}
