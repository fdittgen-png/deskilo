// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The first step of creating a business on a server that takes none: the sentence and the way to another server, before
// anything is typed. The server is asked once while the creation is open.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/navigation/routes.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../../../core/ui/adaptive/page_measure.dart';
import '../../../../../core/ui/inline_banner.dart';
import '../../../../../core/ui/kit/page_bar.dart';
import '../../../domain/creation_room.dart';
import '../../../providers/creation_room_provider.dart';

/// Whether the creation stops because the server takes no new business. Watched at every step, so that the question is asked
/// once and not again on the way back. With [sent], a creation whose answer never arrived is still repeated: the server
/// answers it with the business it made.
bool stopsForRoom(WidgetRef ref, {required bool sent}) {
  final room = ref.watch(creationRoomProvider).value ?? CreationRoom.open;
  return !sent && room != CreationRoom.open;
}

/// The page that stands in for the form while the server has no room.
class OnboardingNoRoomPage extends StatelessWidget {
  const OnboardingNoRoomPage({required this.actions, required this.header, super.key});

  final List<Widget> actions;

  /// The Create / Join switch, or the host the business would be created on.
  final Widget header;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: pageBar(context, title: l10n.onboardingTitle, actions: actions),
      body: Center(
        child: SingleChildScrollView(
          padding: AppSpacing.xlAll,
          child: FormColumn(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.xl,
              children: [
                header,
                InlineBanner(
                  key: const ValueKey('onboarding-no-room'),
                  icon: Icons.dns_outlined,
                  severity: InlineBannerSeverity.info,
                  text: l10n.refusalServerTakesNoBusiness,
                ),
                FilledButton.icon(
                  key: const ValueKey('onboarding-no-room-connect'),
                  icon: const Icon(Icons.add_link_rounded),
                  label: Text(l10n.portalConnect),
                  onPressed: () => context.push(Routes.connections),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
