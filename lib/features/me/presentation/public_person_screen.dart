// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2211 — /p/:id, for anyone, signed in or not: a person's public profile,
// exactly the three fields they published. An unpublished, withdrawn or
// unknown profile reads the same neutral sentence.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/loading_view.dart';
import '../../../core/ui/me_kit/me_card.dart';
import '../../../core/ui/me_kit/me_columns.dart';
import '../../../core/ui/me_kit/me_page.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../providers/public_profile_providers.dart';
import 'me_public_card.dart';

class PublicPersonScreen extends ConsumerWidget {
  const PublicPersonScreen({super.key, required this.userId});
  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return MePage(
      title: l10n.publicProfileTitle,
      child: switch (ref.watch(publicPersonProvider(userId))) {
        AsyncData(value: final person?) => ListView(
          key: const ValueKey('public-person'),
          padding: const EdgeInsets.all(MeSpace.s4),
          children: [
            MeReadingColumn(
              child: MeCard(
                child: MeWhoIs(
                  keys: 'public-person',
                  name: person.name,
                  profession: person.profession.isEmpty ? null : person.profession,
                  bio: person.bio.isEmpty ? null : person.bio,
                ),
              ),
            ),
          ],
        ),
        // #4414 kept: an unreadable public profile reads as gone, never probed
        AsyncData() || AsyncError() => MeNothing(
          key: const ValueKey('public-person-unavailable'),
          icon: Icons.person_off_outlined,
          text: l10n.publicPersonUnavailable,
        ),
        _ => const LoadingView(),
      },
    );
  }
}
