// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A place on Today: its business in its colour, where the person stands there in plain words, and where booking is allowed
// the button that leads to it. The whole entry is one button (the place, or the request's status); the server and what was
// verified there are said on the page of all places.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/ui/me_kit/me_business_date.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/member.dart';
import '../../workspace/presentation/member_labels.dart';
import '../../workspace/presentation/widgets/workspace_avatar.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/personal_spaces_view.dart';
import '../domain/personal_workspace_refs.dart';
import '../providers/space_attention_provider.dart';
import 'me_place.dart';

class PersonalSpaceCompactRow extends ConsumerWidget {
  const PersonalSpaceCompactRow({super.key, required this.row});

  final PersonalSpaceRow row;

  /// Where the person stands, in plain words: their role there once [member] is read.
  static String stand(AppLocalizations l10n, PersonalSpaceEntry entry, Member? member) {
    final ref = entry.ref;
    if (ref.freshness == RefFreshness.unavailable) return l10n.meRefUnverified;
    return switch (ref.status) {
      RefStatus.pending => l10n.mePlaceRequestSent,
      RefStatus.active => member == null ? l10n.mePlaceMember : memberRoleLabel(l10n, member),
      _ => l10n.meRefNoRelationship,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final entry = row.main;
    final id = entry.ref.networkId;
    final name = entry.ref.label ?? l10n.meRefUnnamed;
    final local = entry.local;
    final open = entry.action == PersonalSpaceAction.open && local != null;
    final pending = entry.action == PersonalSpaceAction.requestStatus;
    final hue = MeTokens.of(context).sourceHueOf(id);
    final memberships = ref.watch(myMembershipsProvider).value ?? const <Member>[]; // empty-ok: "Member" until the role is read
    final member = memberships.where((m) => m.workspaceId == local?.id).firstOrNull;
    final waiting = ref.watch(spaceAttentionCountsProvider.select((counts) => counts[local?.id] ?? 0));
    return KeyedSubtree(
      key: ValueKey('my-space-$id'),
      child: MeEntry(
        key: ValueKey('my-space-row-$id'),
        title: name,
        hue: hue,
        standing: pending ? MeStanding.waiting : MeStanding.settled,
        face: BusinessFace(id: id, name: name, here: entry.ref.hostedHere),
        corner: waiting == 0 ? null : PlaceWaiting(key: ValueKey('my-space-waiting-$id'), waiting),
        lines: [
          Text(
            [
              stand(l10n, entry, member),
              ?businessDateWords(ref, l10n, ref.watch(personalFormatProvider), local?.id ?? ''),
            ].join(' · '),
          ),
        ],
        // the test side of a business is entered, never booked from here
        button: open && !entry.isTest
            ? FilledButton.tonal(
                key: ValueKey('my-space-open-$id'),
                onPressed: () => openMySpace(ref, context, local),
                child: Text(l10n.meNextBook),
              )
            : null,
        onTap: open
            ? () => openMySpace(ref, context, local)
            : pending
            ? () => context.push(Routes.applications)
            : null,
      ),
    );
  }
}
